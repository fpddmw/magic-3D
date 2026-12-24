"""Transport the painter's grain along authored M10 hair sections without a seam at 2 pi."""
import json,struct
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from panel_skin import Bundle


def groom(path):
    g=Bundle.__new__(Bundle)
    data=path.read_bytes()
    n=struct.unpack_from('<I',data,12)[0]
    g.g=json.loads(data[20:20+n])
    g.buf=bytearray(data[28+n:])
    for m in g.g['meshes']:
        for p in m['primitives']:
            if m['name'].startswith('Hair_Under'):continue
            a=p['attributes']
            pos=g.array(a['POSITION'])
            tri=g.array(p['indices']).reshape(-1,3).astype(int)
            pairs=coo_matrix((np.ones(tri.size),(tri.ravel(),np.roll(tri,1,axis=1).ravel())),shape=(len(pos),len(pos)))
            count,groups=connected_components(pairs,directed=False)
            uv=np.zeros((len(pos),2),'f')
            bands=uv.copy()
            for j in range(count):
                idx=np.where(groups==j)[0]
                face=tri[groups[tri[:,0]]==j][0]
                cols=np.min(abs(face[1:]-face[0]))
                if cols<3 or cols>24 or len(idx)%cols:continue
                ring=pos[idx].reshape(-1,cols,3)
                center=ring.mean(1)
                extent=np.linalg.norm(ring-center[:,None,:],axis=2).max(1)
                length=np.r_[0,np.cumsum(np.linalg.norm(np.diff(center,axis=0),axis=1))]
                theta=np.arange(len(idx))%cols*2*np.pi/cols+.25*j
                uv[idx]=np.c_[np.cos(theta),np.sin(theta)]
                bands[idx]=np.repeat(np.c_[length,extent],cols,axis=0)
            a['TEXCOORD_0']=g.put(uv)
            a['TEXCOORD_1']=g.put(bands)
    g.buf.extend(bytes(-len(g.buf)%4))
    g.g['buffers'][0]['byteLength']=len(g.buf)
    js=json.dumps(g.g,ensure_ascii=False,separators=(',',':')).encode()
    js+=b' '*(-len(js)%4)
    path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(js)+len(g.buf)+28,len(js),b'JSON')+js+
        struct.pack('<I4s',len(g.buf),b'BIN\0')+g.buf)
