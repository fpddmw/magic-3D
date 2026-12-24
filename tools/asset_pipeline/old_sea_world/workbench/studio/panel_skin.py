"""Publish sparse, independently skinned supports from the actual fitted panels.
Positions and normals use the GLB rest basis. Units are metres on disk.
"""
import argparse
import hashlib
import json
import shutil
import struct
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

DTYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Bundle:
    def __init__(self, src):
        self.src = Path(src)
        self.m = json.loads((self.src / 'motion.json').read_text())
        data = (self.src / self.m['file']).read_bytes()
        if hashlib.sha256(data).hexdigest() != self.m['sha256']:
            raise ValueError("动作与蒙皮版本不符")
        size = struct.unpack_from('<I', data, 12)[0]
        self.g = json.loads(data[20:20+size])
        self.buf = bytearray(data[28+size:])
        self.skin = self.g["skins"][0]
        self.ibm = self.array(self.skin["inverseBindMatrices"])
        self.parts = {p["key"]: p for p in self.m['parts'].values()}

    def array(self, i):
        a = self.g['accessors'][i]
        b = self.g['bufferViews'][a['bufferView']]
        dtype = np.dtype(DTYPES[a['componentType']])
        n = WIDTH[a['type']]
        return np.ndarray((a["count"], n), dtype, buffer=self.buf,
                          offset=b.get("byteOffset", 0)+a.get("byteOffset", 0),
                          strides=(b.get("byteStride", dtype.itemsize*n), dtype.itemsize)).copy()

    def put(self, data, dtype=5126, bounds=False):
        x = np.asarray(data, dtype=DTYPES[dtype]).reshape(len(data), -1)
        if not np.isfinite(x).all():
            raise ValueError("非有限坐标")
        buf = self.g['bufferViews']
        a = dict(bufferView=len(buf), componentType=dtype, count=len(x),
                 type={v:k for k,v in WIDTH.items()}[x.shape[1]])
        if bounds:
            a.update(min=x.min(0).tolist(), max=x.max(0).tolist())
        self.buf.extend(bytes(-len(self.buf)%4))
        buf.append(dict(buffer=0, byteOffset=len(self.buf), byteLength=x.nbytes))
        self.buf.extend(x.tobytes())
        self.g['accessors'].append(a)
        return len(self.g['accessors'])-1

    def joint(self, name):
        return next(i for i, j in enumerate(self.skin['joints']) if self.g['nodes'][j]['name']==name)

    def prim(self, key):
        return self.g['meshes'][self.parts[key]['mesh']]['primitives'][0]

    def save(self, out):
        dst = Path(out)
        if dst.resolve()==self.src.resolve() or (dst/'motion.json').exists():
            raise ValueError("请另存为新版本")
        dst.mkdir(exist_ok=True, parents=True)
        self.skin["inverseBindMatrices"] = self.put(self.ibm)
        self.buf.extend(bytes(-len(self.buf)%4))
        self.g['buffers'][0]['byteLength']=len(self.buf)
        chunk = json.dumps(self.g, ensure_ascii=False,separators=(',',':')).encode()
        chunk += b' '*(-len(chunk)%4)
        data = struct.pack('<4sIII4s',b'glTF',2,len(chunk)+28+len(self.buf),len(chunk),b'JSON')+chunk
        data += struct.pack('<I4s',len(self.buf),b'BIN\0')+self.buf
        (dst/self.m['file']).write_bytes(data)
        self.m['sha256']=hashlib.sha256(data).hexdigest()
        for file in ['locks.glb','CREDITS.txt','tailoring.json']:
            if (self.src/file).is_file():
                shutil.copyfile(self.src/file,dst/file)
        (dst/'motion.json').write_text(json.dumps(self.m,ensure_ascii=False,allow_nan=False))

    def panel(self, spec, order, supports, spacing):
        key, anchor = spec['key'], spec['anchor']
        group = [key]+spec.get('trim',[])
        extra = self.m['extra']
        cfg = extra.setdefault("wardrobe",dict(items={},obstacles=[]))
        fit = np.eye(4)
        fit[:3] = extra.get('fit_pose',fit[:3])
        def position(k,surface=0):
            p = self.array(self.g['meshes'][self.parts[k]['mesh']]['primitives'][surface]['attributes']['POSITION'])
            return p@fit[:3,:3].T+fit[:3,3]
        xyz=position(key)
        # Cluster surface samples, not rings. For a slit use the chart cut so
        # the two lips remain disconnected even when almost touching.
        def chart(p):
            if 'cut' not in spec:
                return p
            a=(np.arctan2(p[:,0],p[:,2])-spec['cut'])%(2*np.pi)
            return np.column_stack((p,a*.13))
        units=chart(xyz)
        ix=np.unique(np.rint(units/spacing),axis=0,return_index=True)[1]
        control=xyz[ix]
        tree=cKDTree(units[ix])
        d,j=tree.query(units[ix],k=7)
        edges=set()
        for i in range(len(ix)):
            for length,b in zip(d[i,1:],j[i,1:]):
                if length<spacing*1.85:
                    edges.add(tuple(sorted((i,int(b)))))
        if len(edges)<len(ix):
            raise ValueError('支撑不足 '+key)
        parent = self.joint(anchor)
        node = self.g['nodes'][self.skin['joints'][parent]]
        prefix="Fabric%02d_"%order
        start=len(self.skin['joints'])
        for i in range(len(ix)):
            n=len(self.g['nodes'])
            name=prefix+str(i)
            self.g['nodes'].append(dict(name=name))
            node.setdefault('children',[]).append(n)
            self.skin['joints'].append(n)
            self.m['bones'].append(name)
        self.ibm=np.vstack((self.ibm,np.repeat(self.ibm[parent:parent+1],len(ix),axis=0)))
        for k in group:
            for surface, primitive in enumerate(self.g['meshes'][self.parts[k]['mesh']]['primitives']):
                attrs=primitive['attributes']
                distance,ids=tree.query(chart(position(k,surface)),k=8)
                if distance[:,0].max()>spacing*2.4:
                    raise ValueError('饰边超出本片 '+k)
                w=np.exp(-np.square(distance/(spacing*.78)))
                w/=w.sum(axis=1)[:,None]
                for t in range(2):
                    span=slice(t*4,t*4+4)
                    attrs['JOINTS_'+str(t)]=self.put(start+ids[:,span],5123)
                    attrs['WEIGHTS_'+str(t)]=self.put(w[:,span])
            cfg['items'].setdefault(k,{}).pop('motion',None)
            cfg['items'][k]['panel']=key
        t=np.clip((spec['top']-control[:,1])/(spec['top']-spec['bottom']),0,1)
        pins=1-np.clip((t-spec.get('fix',.035))/.18,0,1)
        sheet=dict(key=key,prefix=prefix,anchor=anchor,points=control.round(6).tolist(),
                   edges=sorted(edges),pins=pins.round(5).tolist(),depth=t.round(5).tolist(),
                   dynamic=spec['response'],targets=group,kind="tailored",spacing=spacing)
        under=spec.get('under')
        if under:
            below=supports[under]
            dist,ids=cKDTree(below).query(control,k=3)
            sheet.update(under=under,links=ids.tolist())
        if "overlap" in spec:
            neighbour=supports[spec["overlap"]]
            distance,idx=cKDTree(neighbour).query(control,k=3)
            sheet.update(overlap=spec["overlap"],adjacent=np.where(distance<spacing*1.55,idx,-1).tolist())
        supports[key]=control
        cfg.setdefault("surfaces",[]).append(sheet)
        print(key,len(control),len(edges))

    def dress(self, recipe):
        extra=self.m.setdefault("extra",{})
        cfg=extra.setdefault("wardrobe",dict(items={},obstacles=[]))
        if cfg.get('surfaces'):
            raise ValueError("已有动态面，请从未绑定副本重新发布")
        required={p['key']:[p['key']]+p.get('trim',[]) for p in recipe['panels']}
        if len(required)!=len(recipe['panels']) or not required:
            raise ValueError("未声明独立衣片")
        extra['required_panels']=required
        extra['contact_segments']=recipe['segments']
        occupied=set()
        surfaces={}
        for i,s in enumerate(recipe['panels']):
            pieces=required[s['key']]
            if occupied.intersection(pieces) or not set(pieces)<=self.parts.keys():
                raise ValueError('缺片或重复映射 '+s['key'])
            occupied.update(pieces)
            self.panel(s,i,surfaces,recipe["spacing"])
        for k,row in cfg['items'].items():
            if 'envelope_mm' in row.get('motion',{}):
                raise ValueError('不允许回落到共享环 '+k)


if __name__=='__main__':
    arg=argparse.ArgumentParser()
    arg.add_argument('source',type=Path)
    arg.add_argument('plan',type=Path)
    arg.add_argument('output',type=Path)
    opt=arg.parse_args()
    kit=Bundle(opt.source)
    kit.dress(json.loads(opt.plan.read_text()))
    kit.save(opt.output)
