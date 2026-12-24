"""Small profiles for closed leather borders, wire, lacings and loops. In mm."""
from cut import *
from finishing.relief import faces_uv


def surface(pos, wrap=True, close=False):
    q,_ = faces_uv(pos,wrap)
    if close:
        n,m = pos.shape[:2]
        row = np.arange(m)
        q = np.vstack((q, np.column_stack((row+(n-1)*m, np.roll(row,-1)+(n-1)*m,
                                          np.roll(row,-1), row))))
    return pos.reshape(-1,3), q[:,[0,1,2,0,2,3]].reshape(-1,3)


def group(chunks):
    p,t=[],[]
    count=0
    for x,f in chunks:
        p.append(x)
        t.append(f+count)
        count+=len(x)
    return np.vstack(p),np.vstack(t)


def wire(axis, out, width, depth=None, sides=12, loop=False, capped=False):
    # 'out' supplies the direction of the short axis for a flattened cord.
    diff = (np.roll(axis,-1,0)-np.roll(axis,1,0)) if loop else np.gradient(axis,axis=0)
    d = unit(diff)
    a = unit(np.cross(out,d))
    b = np.cross(d,a)
    w = np.broadcast_to(width,(len(axis),))[:,None,None]
    h = np.broadcast_to(depth,(len(axis),))[:,None,None] if depth is not None else w
    t = np.arange(sides)[None,:,None]*(2.*np.pi/sides)
    p = axis[:,None]+a[:,None]*w*np.cos(t)+b[:,None]*h*np.sin(t)
    x,f = surface(p,True,loop)
    if capped and not loop:
        j=np.arange(sides)
        begin=np.column_stack((j,np.full(sides,len(x)),np.roll(j,-1)))
        end=np.column_stack((j+len(x)-sides,np.roll(j,-1)+len(x)-sides,np.full(sides,len(x)+1)))
        x=np.vstack((x,axis[[0,-1]]))
        f=np.vstack((f,begin,end))
    return x,f
