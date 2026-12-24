"""Stage 4.1. Build an editable sculpt study over an intact fitting."""
import argparse
from press import Press,ROOM
import fold
import mantle
import shoe
import jewel


def compose(edition, source, work=ROOM, parent=None, stage='wrap'):
    p = Press(work/'actors'/source,work/'actors'/edition)
    p.inlay = stage in ('braid','metal')
    fold.inner(p)
    if stage!='inner': mantle.flaps(p)
    if stage not in ('inner','lap'): mantle.shoulders(p)
    if stage not in ('inner','lap','wrap'): shoe.boots(p)
    if stage=='metal': jewel.jewels(p)
    p.save(parent)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('edition')
    parser.add_argument('--source',default='S15')
    parser.add_argument('--parent')
    parser.add_argument('--stage',default='wrap',choices=['inner','lap','wrap','shoe','braid','metal'])
    args = parser.parse_args()
    compose(args.edition,args.source,parent=args.parent,stage=args.stage)
