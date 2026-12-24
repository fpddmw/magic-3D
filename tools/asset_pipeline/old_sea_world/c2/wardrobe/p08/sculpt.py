"""Refine the fitted copy in the 781 dress coordinates. Shared fields keep welt and cloth together."""
from pathlib import Path
import numpy as np
from panel_skin import Bundle


def fade(x, a, b):
    q = np.clip((x-a)/(b-a), 0, 1)
    return q*q*(3-2*q)


def valley(t):
    return np.cos(t) - .32*np.cos(2*t)


def field(p, k):
    x,y,z = p.T
    back = fade(z,-.03,-.15)
    fall = fade(y,1.07,.5)
    a = np.arctan2(x-.028*y,z+.035)
    sn,cs = np.sin(a), np.cos(a)
    h = 0.*a
    if k in ('绕腰绉带','腰上压襻'):
        h += .0025+.014*back
        h += .0014*valley(y*183.-x*20)
    elif k in ('blue','fold','lap'):
        # Suppress the hidden turn-in under the sash. Deepen the inverted pleats at the back.
        h -= .012*fade(y,.96,1.058)
        if k == 'lap':
            h += (.010*back+.002)*fade(y,1.02,.83)
        # Folds converge toward the carrying hip. Different frequencies for the linen and the skirt.
        if k=='blue':
            h += fall*(.0033*valley(15*a + 2.5*y + .4*np.sin(6*a)))
        else:
            slope = (1 if k=='lap' else -1)
            h += fade(y,1.06,.72)*(.0039*valley(12*a+slope*8*y+.9*np.sin(4*a+5*y))+
                 .0008*np.sin(19*a+13*y))
            h += .0019*fade(z,0,.12)*valley(49*y-34*x*slope+1.4*np.cos(7*x))
    elif k in ('前斜披','背斜披'):
        v = y - x*.79 + x*x*2.25
        amount=fade(y,1.03,1.15)*fade(y,1.39,1.32)
        cs,sn = (1. if k=='前斜披' else -1.)+.0*x, .0*x
        h += amount*(.0038*valley(v*82.+np.sin(16*x))+.0011*np.sin(v*130+15*x))
        if k=='前斜披':
            h += .006*fade(y,1.2,1.107)
        if k=='背斜披':
            h -= .01*fade(y,1.16,1.06)
    else:
        # Fold the short return at each elbow back over a fluted, open cuff.
        side = 1 if k=='左开袖' else -1
        s = side*x-(.23 if side==1 else .18)
        u = z + .33*s
        amount=fade(y,1.35,1.16)
        h += (.0046*valley(u*82+5*y)+.002*np.sin(u*113-8*y))*amount
        sn,cs = side+0*x, .0*x
    return p + np.column_stack((sn*h,0*h,cs*h))


def sculpt(b):
    xf = np.array(b.m['extra']['fit_pose'])
    r,t = xf[:,:3],xf[:,3]
    for key, part in b.parts.items():
        k = key.split('.')[-1].removeprefix('G10_').removeprefix('双织线_')
        if k in ('灰蓝内裙','左内襟','右反襟'):
            k = dict(灰蓝内裙='blue',左内襟='fold',右反襟='lap')[k]
        if k not in ('绕腰绉带','腰上压襻','blue','fold','lap','前斜披','背斜披','左开袖','右开袖'):
            continue
        for prim in b.g['meshes'][part['mesh']]['primitives']:
            a=prim['attributes']
            x=b.array(a['POSITION'])@r.T+t
            n=b.array(a['NORMAL'])@r.T
            # Transform normals by the inverse transpose of the same field, including the edge wall.
            eps=.00035
            jac=np.stack([(field(x+axis,k)-field(x-axis,k))/(2*eps) for axis in np.eye(3)*eps],1)
            nn=(np.linalg.pinv(jac)@n[:,:,None])[:,:,0]@r
            a['NORMAL']=b.put(nn/np.maximum(1.e-7,np.linalg.norm(nn,axis=1)[:,None]))
            a['POSITION']=b.put((field(x,k)-t)@r,bounds=True)
    b.m['title']='旧海之下 · 女法师    /    逐片试衣'
    b.m['extra']['wardrobe']['version_note']='M4 / G02 + fitted edges, separate lower panels'


if __name__=='__main__':
    import sys
    src, out = map(Path,sys.argv[1:])
    bundle=Bundle(src)
    sculpt(bundle)
    bundle.save(out)
