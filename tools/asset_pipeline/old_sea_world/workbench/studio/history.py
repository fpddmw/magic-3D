"""Version records. Only the record of an open draft may change, never its source files."""

import hashlib
import json
import os
import re
import struct
import zlib
from contextlib import contextmanager
from datetime import UTC, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

from .files import load_recipe
from .model import stable
from .rig import dump
from .views import BODY, VIEWS

FORMAT = "old-sea-revision/1"
RECORD = "revision.json"
BASE_VIEWS = ("front", "side")
STATUS = {
    "base": "起点",
    "draft": "草稿",
    "keep": "内部保留",
    "rework": "退修",
    "submit": "待用户评图",
}
NOTES = {
    "aim": "修改目标",
    "reference": "依据",
    "protect": "保护项",
    "reason": "决定理由",
}
PNG = b"\x89PNG\r\n\x1a\n"
META = b"OldSeaRevision\x00"


def now():
    return datetime.now(UTC).isoformat(timespec="seconds")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def checksum(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def valid_id(value):
    if not isinstance(value, str) or not re.fullmatch(r"[\w-]{1,64}", value):
        raise ValueError("版本名只用中英文、数字、短线或下划线，最长 64 字符")
    return value


def locate(path):
    """Only a real snapshot or one of its three named files carries ancestry."""
    p = Path(path).expanduser().resolve()
    if p.name in (RECORD, "study.json", "edit.blend") and not p.is_dir():
        p = p.parent
    if p.parent.name != "versions" or not (p / RECORD).is_file():
        raise ValueError(f"没有版本记录，旧文件需先另存为起点 · {p}")
    return p


def folders(project):
    base = Path(project) / "versions"
    if base.is_symlink():
        raise ValueError("版本目录不能是链接")
    return sorted(
        p for p in base.glob("*") if not p.name.startswith(".") and (p / RECORD).is_file()
    )


def cameras(src):
    return BODY if src["identity"].get("profile") in ("old_sea_body", "old_sea_studio") else VIEWS


def required(table):
    return (*BASE_VIEWS, "back") if table is BODY else BASE_VIEWS


def read(folder):
    if folder.is_symlink() or (folder / RECORD).is_symlink():
        raise ValueError("版本目录不能是链接")
    data = load_recipe(folder / RECORD)
    src = data["source"]
    if data["format"] != FORMAT or valid_id(src["id"]) != folder.name:
        raise ValueError(f"目录与版本身份不一致 · {folder.name}")
    if digest(stable(src).encode()) != data["key"]:
        raise ValueError(f"源件记录有变化 · {folder.name}")
    if src["parent"]:
        valid_id(src["parent"]["id"])
    table = cameras(src)
    if not set(required(table)) <= set(src["required"]) <= set(table):
        raise ValueError("必要机位记录不完整")
    if data["state"] not in STATUS or (data["state"] == "base") != (src["parent"] is None):
        raise ValueError("无效的版本状态")
    if not set(data["images"]) <= set(table):
        raise ValueError("图片所属机位未登记")
    return data


def source_issues(folder, rec):
    issues = []
    files = rec["source"]["files"]
    if not {"study.json", "edit.blend"}.issubset(files) or set(files) - {
        "study.json",
        "edit.blend",
        "reference.json",
        "reference.png",
        "reference.jpg",
        "reference.jpeg",
    }:
        return ["版本原件清单无效"]
    for file in files:
        path = folder / file
        if path.is_symlink() or not path.is_file():
            issues.append("缺少原件 " + file)
        elif checksum(path) != rec["source"]["files"][file]:
            issues.append("原件指纹不符 " + file)
    return issues


def lineage(folder, rec, verified=None):
    """Check every parent link, never infer a parent by date or by a similar filename."""
    seen = set()
    while True:
        if folder.name in seen:
            raise ValueError("父版关系循环")
        seen.add(folder.name)
        # Share successful reads only during a single offline page build.
        if verified is None or (folder, rec["key"]) not in verified:
            issues = source_issues(folder, rec)
            if issues:
                raise ValueError(folder.name + " · " + "，".join(issues))
            if verified is not None:
                verified.add((folder, rec["key"]))
        yield folder, rec
        parent = rec["source"]["parent"]
        if not parent:
            return
        folder = folder.parent / parent["id"]
        previous = read(folder)
        if (
            previous["key"] != parent["key"]
            or rec["source"]["project"] != previous["source"]["project"]
            or rec["source"]["identity"] != previous["source"]["identity"]
        ):
            raise ValueError("父版来源、底网或规则不一致 · " + folder.name)
        rec = previous


def checked(path):
    folder = locate(path)
    rec = read(folder)
    list(lineage(folder, rec))
    return folder, rec


@contextmanager
def editing(folder):
    """Stage the whole batch. Cancellation keeps the previous shots and manifest intact."""
    lock = folder / ".editing"
    try:
        lock.mkdir()
    except FileExistsError as err:
        raise ValueError("此版正在写入，请稍后重试 · " + folder.name) from err
    try:
        with TemporaryDirectory(dir=lock) as tmp:
            stage = Path(tmp)
            data = read(folder)
            original = data["key"]
            yield data, stage
            if data["key"] != original or original != digest(stable(data["source"]).encode()):
                raise ValueError("源版本只读")
            dump(stage / RECORD, data)
            pending = []
            for shot in stage.glob("*.png"):
                target = image_path(folder, shot.name)
                if target.exists():
                    raise FileExistsError(target)
                pending.append((shot, target))
            published = []
            try:
                for shot, target in pending:
                    target.parent.mkdir(exist_ok=True)
                    shot.rename(target)
                    published.append(target)
                os.replace(stage / RECORD, folder / RECORD)
            except OSError:
                for target in published:
                    target.unlink(missing_ok=True)
                raise
    finally:
        lock.rmdir()


def stamp(image, record, view, setup):
    """Add one PNG text chunk. No pixel data changes. Even identical frames have distinct owners."""
    data = image.read_bytes()
    if not data.startswith(PNG) or data[12:16] != b"IHDR":
        raise ValueError("工作台出图需要 PNG")
    info = {
        "id": record["source"]["id"],
        "source": record["key"],
        "view": view,
        "setup": digest(stable(setup).encode()),
    }
    chunk = b"tEXt" + META + json.dumps(info, sort_keys=True).encode("ascii")
    encoded = struct.pack(">I", len(chunk) - 4) + chunk + struct.pack(">I", zlib.crc32(chunk))
    data = data[:33] + encoded + data[33:]
    image.write_bytes(data)
    return {"file": image.name, "sha256": digest(data), "setup": setup}


def image_path(folder, filename):
    path = folder / "views" / filename
    if not re.fullmatch(r"[\w-]+\.png", filename) or path.is_symlink() or path.parent.is_symlink():
        raise ValueError("无效的视图路径")
    return path


def photo(folder, rec, key):
    shot = rec["images"].get(key)
    if not shot:
        raise ValueError("未生成")
    path = image_path(folder, shot["file"])
    if not path.is_file():
        raise ValueError("文件缺失")
    data = path.read_bytes()
    if data[:8] != PNG or data[37:41] != b"tEXt" or not data.startswith(META, 41):
        raise ValueError("没有原始出图记录")
    length = struct.unpack(">I", data[33:37])[0]
    info = json.loads(data[41 + len(META) : 41 + length])
    if info["source"] != rec["key"] or info["id"] != rec["source"]["id"]:
        raise ValueError("错版图片，来自 " + str(info["id"]))
    if info["view"] != key:
        raise ValueError("错机位，来自 " + str(info["view"]))
    if digest(data) != shot["sha256"] or digest(stable(shot["setup"]).encode()) != info["setup"]:
        raise ValueError("图像或出图条件有变化")
    return data


def label(key):
    return (VIEWS if key in VIEWS else BODY)[key][0]


def shots(folder, rec, keys):
    """Only include verified images. Missing views have a precise reason, no substitute picture."""
    verified, errors = {}, {}
    for key in keys:
        try:
            verified[key] = photo(folder, rec, key)
        except (ValueError, OSError, KeyError, TypeError) as exc:
            errors[key] = str(exc)
    return verified, errors


def audit(folder, rec, verified=None):
    """Check actual files on demand, including the comparison shots of the designated parent."""
    src = rec["source"]
    errors = []
    try:
        chain = list(lineage(folder, rec, verified))
    except (ValueError, OSError, KeyError, TypeError) as exc:
        return ["无法复查源件 · " + str(exc)]
    required = src["required"]

    def label(key):
        return cameras(src)[key][0]

    current, bad = shots(folder, rec, required)
    errors.extend(f"本版{label(k)} · {err}" for k, err in bad.items())
    if len(chain) < 2:
        return errors
    previous, parent = chain[1]
    other, bad = shots(previous, parent, required)
    errors.extend(f"父版{label(k)} · {err}" for k, err in bad.items())
    for key in required:
        if (
            key in current
            and key in other
            and rec["images"][key]["setup"] != parent["images"][key]["setup"]
        ):
            errors.append(
                label(key) + " · 父版和本版的机位、动作帧、方向、光照、可见层或出图条件不符"
            )
    notes = rec["notes"]
    empty = [title for field, title in NOTES.items() if not notes.get(field, "").strip()]
    if empty:
        errors.append("缺少" + "、".join(empty))
    for key in required:
        if not notes["seen"].get(key, "").strip():
            errors.append("未记观察 · " + label(key))
    if notes.get("weak") not in required:
        errors.append("请从必要视角中指出最弱画面")
    return errors


def note(folder, fields, decision="draft", manual=None):
    """A failed submission keeps its draft and refusal. No operator can sign off aesthetics."""
    if decision not in ("draft", "keep", "rework", "submit"):
        raise ValueError("未知决定")
    with editing(folder) as (rec, stage):
        if rec["state"] in ("submit", "rework", "base"):
            raise ValueError("起点、待评和退修记录只读，请从此版另存")
        if rec["state"] == "keep" and (fields or manual or decision != "submit"):
            raise ValueError("保留版只可原样送评，修改请另存")
        notes = rec["notes"]
        for key, value in fields.items():
            if key == "seen":
                if not set(value).issubset(cameras(rec["source"])):
                    raise ValueError("观察记录的机位不正确")
                notes["seen"].update({k: v.strip() for k, v in value.items()})
            elif key in NOTES or key == "weak":
                notes[key] = value.strip()
            else:
                raise ValueError("未知记录项 " + key)
        if manual:
            data = Path(manual).read_bytes()
            if not data.startswith(PNG):
                raise ValueError("人工补图只接受 PNG")
            dest = stage / ("manual-" + uuid4().hex + ".png")
            with dest.open("xb") as f:
                f.write(data)
            rec["manual"].append(
                {"file": dest.name, "name": Path(manual).name, "sha256": digest(data)}
            )
        issues = audit(folder, rec)
        refuse = []
        if decision in ("submit", "keep"):
            refuse = issues
        if decision == "rework" and not notes["reason"].strip():
            refuse = ["请写明退修原因"]
        if not refuse:
            rec["state"] = decision
        rec["events"].append({"at": now(), "action": decision, "errors": refuse})
    return refuse
