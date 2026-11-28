"""Render original small metallic gestures for the pickup, seal and severance."""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[2]/'game/art_lab/f13_f16'
RATE = 32000

def write(name, y):
    with wave.open(str(OUT/(name+'.wav')),'wb') as f:
        f.setparams((1,2,RATE,len(y),'NONE','not compressed'))
        f.writeframes(np.int16(np.clip(y,-1,1)*32767).tobytes())

def build():
    rng=np.random.default_rng(13016)
    for name,freq,duration,decay in [('burin',540,1.2,5),('thread',220,1.5,3.4),('part',129,1.0,4.8),('receipt',330,1.65,2.7)]:
        t=np.arange(round(RATE*duration))/RATE
        y=np.zeros_like(t)
        for i,(ratio,amp) in enumerate([(1,.40),(1.5,.155),(2.013,.12),(2.736,.08),(4.08,.04)]):
            y+=amp*np.exp(-t*(decay+.9*i))*np.sin(2*np.pi*freq*ratio*t)
        hiss=rng.normal(0,.065,t.size)
        y+=np.diff(hiss,prepend=hiss[0])*np.exp(-t*(15 if name=='burin' else 55))
        y*=np.minimum(t/.008,1)*np.minimum((duration-t)/.05,1)
        write(name,y)
    t=np.arange(RATE*10)/RATE
    y=sum(amp*np.sin(2*np.pi*f*t+.28*np.sin(2*np.pi*t/6.5)) for f,amp in [(55,.10),(82.4,.053),(110.35,.030),(164.65,.018)])
    write('vault',y*np.minimum(t/.45,1)*np.minimum((10-t)/.7,1))

if __name__=='__main__':
    build()
