"""F4 dynamics in the tailoring workbench. Build artifacts stay in .local."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import platform
import shutil
import subprocess
import tempfile
import urllib.request

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[4]
HOME = ROOT / '.local/old_sea_workbench/dynamics'
PLATFORM = HOME / 'platform'


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def sources():
    for row in (HERE / 'upstream.lock').read_text().splitlines():
        digest_hex, project, commit, name = row.split()
        dest = HOME / 'upstream' / project / name
        if not dest.is_file():
            url = f'https://raw.githubusercontent.com/{project}/{commit}/{name}'
            with urllib.request.urlopen(url, timeout=60) as source:
                data = source.read()
            if hashlib.sha256(data).hexdigest() != digest_hex:
                raise ValueError(f'上游原件不匹配 {name}')
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
        if digest(dest) != digest_hex:
            raise ValueError(f'原件已改变，保留并请另存 {dest}')
        if name == 'LICENSE':
            assert digest(HERE / 'notices' / (project.split('/')[-1] + '.txt')) == digest_hex
        print(project, commit[:12], name)


def build():
    selected = os.environ.get('GODOT') or os.environ.get('GODOT_BIN')
    candidates = [selected] if selected else [
        ROOT / '.local/godot/Godot.app/Contents/MacOS/Godot',
        '/Applications/Godot.app/Contents/MacOS/Godot', 'godot']
    godot = next((Path(exe).resolve() for p in candidates
                  if (exe := shutil.which(str(p)))), None)
    if not godot:
        raise FileNotFoundError('请将 GODOT_BIN 指向本机 Godot 4.5')
    prefix = 'macos' if platform.system() == 'Darwin' else 'linux'
    suffix = 'dylib' if prefix == 'macos' else 'so'
    flags = ['-dynamiclib'] if prefix == 'macos' else ['-fPIC', '-shared']
    compiler = os.environ.get('CXX', 'clang++')
    native = HERE / 'native'
    PLATFORM.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(prefix='tailoring-', dir=PLATFORM) as workspace:
        wd = Path(workspace)
        subprocess.run([godot, '--headless', '--log-file', wd / 'godot.log',
                        '--dump-gdextension-interface'], cwd=wd, check=True)
        abi = wd / 'gdextension_interface.h'
        files = sorted(native.glob('*.cpp'))
        library = f'libtailoring.{suffix}'
        binary = wd / library
        cmd = [compiler, '-std=c++17', '-O3', '-Wall', '-Wextra', '-ffp-contract=fast',
               '-fvisibility=hidden', *flags, '-I', wd, *files, '-o', binary]
        subprocess.run(cmd, check=True)
        binary.replace(PLATFORM / library)
        config = '[configuration]\nentry_symbol = "drape_init"\ncompatibility_minimum = "4.5"\n'
        config += f'\n[libraries]\n{prefix} = "{library}"\n'
        (PLATFORM / 'tailoring.gdextension').write_text(config)
        info = {'library': library, 'sha256': digest(PLATFORM / library), 'abi': digest(abi),
                'compiler': subprocess.check_output([compiler, '--version'], text=True).splitlines()[0],
                'inputs': {str(p.relative_to(HERE)): digest(p) for p in
                           [*files, *sorted(native.glob('*.h')), HERE / 'upstream.lock']}}
        (PLATFORM / 'build.json').write_text(json.dumps(info, indent=2) + '\n')
        shutil.copytree(HERE / 'notices', PLATFORM / 'notices', dirs_exist_ok=True)
    print(PLATFORM / library)


def main():
    cli = argparse.ArgumentParser(description='F4 衣料与发束')
    jobs = cli.add_subparsers(dest='job', required=True)
    jobs.add_parser('sources', help='按固定版本取得并核对上游工程的参考原件')
    jobs.add_parser('build', help='为本机的工作台与 Godot 共用入口构建原生库')
    prepare = jobs.add_parser('prepare', help='从现有 F3 试件取得纸样、挂点和障碍')
    prepare.add_argument('source', type=Path)
    prepare.add_argument('recipe', type=Path)
    prepare.add_argument('--spacing', type=float, default=.034)
    fit = jobs.add_parser('fit', help='按制版清单另存动态试穿，原件只读')
    fit.add_argument('recipe', type=Path)
    fit.add_argument('output', type=Path)
    args = cli.parse_args()
    if args.job == 'sources':
        sources()
    elif args.job == 'build':
        build()
    elif args.job == 'prepare':
        from publish import default
        default(args.source, args.recipe, args.spacing)
    elif args.job == 'fit':
        from publish import Fitting
        Fitting(args.recipe, args.output).dress().save()


if __name__ == '__main__':
    main()
