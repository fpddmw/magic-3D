"""Build the approved B/A pairing, and retain each independent solved shell on the 05 pose."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from draft import files, np, start, read, pieces, SimpleNamespace, fitting, drape
from garment import source
from studio.rig import write
from supports import comb, fittings


def pair(r, base):
    items = []
    for i, v in enumerate(("B", "A")):
        src = base / ("p3" + v)
        design = files.load_recipe(src / "cut.json")
        name, rec, d = source(src, design)[i]
        stages = dict(np.load(base / ("d5" + v) / f"{i}.npz"))
        items.append((name, rec, d, stages))
    return items


def plain(r, name, rec, d, v=None):
    rec = dict(rec, spec={**rec["spec"], "studio": {**rec["spec"]["studio"], "binding": {}}})
    ob = fitting.make(SimpleNamespace(scene=r.scene, arm=None), name, rec, d)
    if v is not None:
        write(ob.data.vertices, v)
        ob.data.update()
    return ob


def build(r, base, src, out, high):
    out.mkdir(parents=True, exist_ok=False)
    fittings(r)
    comb(r)
    for name, rec, d, q in pair(r, base):
        plain(r, name, rec, d, q["finish"])
    items = {}
    for k, n in pieces.items():
        rec, d = read(src / k)
        items[k] = (n, rec, d, plain(r, n, rec, d))
    drape.save(out, "S1")
    if high:
        sculpt(r, base, items, out)


from pleats import sculpt

if __name__ == "__main__":
    base, src, out, *opts = sys.argv[sys.argv.index("--") + 1 :]
    build(start(), Path(base), Path(src), Path(out), "high" in opts)
