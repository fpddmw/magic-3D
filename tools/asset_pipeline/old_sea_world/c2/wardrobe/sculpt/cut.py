"""Fitting coordinates for the 05 study. No run-time animation samples are baked here."""
from pathlib import Path
import json
import sys
import numpy as np

HERE = Path(__file__).resolve().parent
BENCH = HERE.parents[2]/'workbench'
ROOT = HERE.parents[5]
DRESS = ROOT/'.local/old_sea_characters/dress'
BASE = DRESS/'refit/actors/Refit21'
ROOM = DRESS/'sculpt'
sys.path[:0] = [str(BENCH/'dynamics'), str(BENCH), str(HERE.parent)]
from publish import Fitting, matrix, fit_bones, point, digest, dump
from panel_skin import Bundle
from stride.bind import morph, undo
from finishing.relief import spline, stroke_field, unit


def read(p):
    return json.loads(Path(p).read_text())


def fade(a, low, high):
    x = np.clip((a-low)/(high-low), 0., 1.)
    return x*x*(3.-2.*x)


class Last:
    """The motion bundle contains the inverse fitting matrices as well as
    the moving skeleton. Use the former in the sculpt room; A01 has a different grip.
    """
    def __init__(self, path=BASE):
        self.path = path
        actor = self.actor = Bundle(path)
        self.asset = matrix(actor.m['extra']['fit_pose'])
        self.layout = actor.m['extra']['dynamics']
        self.sheets = {item['key']:item for item in self.layout['surfaces']}
        self.bones = fit_bones(actor, 'sample_05')
        self.joints = [actor.g['nodes'][j]['name'] for j in actor.skin['joints']]
        self.rest = np.array([self.bones[n] for n in self.joints]) @ actor.ibm.reshape(-1,4,4).transpose(0,2,1)
        clip = actor.g['animations'][0]
        key = actor.parts['skin']['node']
        sampler = next(c['sampler'] for c in clip['channels'] if
                       c['target'] == dict(node=key,path='weights'))
        self.bend = actor.array(clip['samplers'][sampler]['output']).ravel()[:len(actor.m['correctives'])]
        self.ref = np.load(path/'reference.npz')
        self.supports = np.load(path/'supports.npz')
        self.labels = {key.split('.')[-1]:key for key in actor.parts}

    def primitives(self, key):
        return self.actor.g['meshes'][self.actor.parts[self.labels.get(key,key)]['mesh']]['primitives']

    def fabric(self, key, n=0):
        name = self.labels.get(key,key)+'/'+str(n)
        return self.ref[name+'/positions'].astype(float), self.ref[name+'/faces'].astype(int)

    def fixed(self, key, n=0):
        p = self.primitives(key)[n]
        a = p['attributes']
        b = self.actor
        j = np.hstack([b.array(a[f]) for f in ('JOINTS_0','JOINTS_1') if f in a]).astype(int)
        w = np.hstack([b.array(a[f]) for f in ('WEIGHTS_0','WEIGHTS_1') if f in a]).astype(float)
        bind = np.zeros((len(j),4,4))
        for i in range(w.shape[1]):
            bind += self.rest[j[:,i]]*w[:,i,None,None]
        x = b.array(a['POSITION']).astype(float)
        if 'targets' in p:
            for d, coef in zip(p['targets'], self.bend, strict=True):
                if coef: x += coef*morph(b,d['POSITION'])
        vertices = np.einsum('nij,nj->ni',bind[:,:3,:3],x) + bind[:,:3,3]
        return vertices, b.array(p['indices']).reshape(-1,3).astype(int), j, w
