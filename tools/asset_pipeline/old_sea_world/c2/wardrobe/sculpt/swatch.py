"""Carry the approved pigment chart through the sculpt layers."""
import shutil
from cut import *


def carry(path,extra=None):
    colour = HERE.parent/'colour'
    chart = read(colour/'zones.json')
    for k in chart['source']:
        chart['source'][k] = digest(path/k)
    chart['slots'].update(extra or {})
    # Nuances within the approved local colour, for reading different planes
    # of the sculpt. Retain the original base tint and the same material IDs.
    shades = {'outsole': ('boot','513f31'), 'welt': ('boot','674d39'),
              'tongue': ('boot','725b48'), 'thong': ('boot','a08365'),
              'stitch': ('boot','b39c7f'), 'pearl': ('metal','f5e6c9')}
    used = {tone for slot in chart['slots'].values() for tone in slot}
    for name,(group,code) in shades.items():
        if name in used:
            chart['tones'][name] = dict(group=group,base=code)
    dump(path/'zones.json',chart)
    shutil.copyfile(colour/'05.json',path/'05.json')


if __name__ == '__main__':
    carry(Path(sys.argv[1]))
