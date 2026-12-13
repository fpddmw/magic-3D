"""Render three dry mono sources, with no timings or event sequence. Requires NumPy."""
from pathlib import Path
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[2] / "game/art_kit"
RATE = 44100
rng = np.random.default_rng(77849)


def write(path, source):
    samples = source * (26000 / max(abs(source)))
    with wave.open(str(ROOT / path), 'wb') as w:
        w.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        w.writeframes(np.round(samples).astype('<i2').tobytes())


def noise(t, low, high):
    f = np.fft.rfftfreq(t.size, 1/RATE)
    weight = 1 / (1 + (f/high)**3) / (1 + (low / np.maximum(.001, f))**3)
    y = np.fft.irfft(np.fft.rfft(rng.normal(size=t.size)) * weight)
    return y / y.std()


def pour():
    t = np.arange(5*RATE)/RATE
    sound = .37*noise(t, 95, 540) + .58*noise(t, 440, 3100)
    sound += .24*noise(t, 1900, 6800)*(1+.16*noise(t, 2, 21))
    for _ in range(640):
        age = (t-rng.uniform(0,5)) % 5
        hz = rng.uniform(312,1700)
        sound += rng.uniform(.04,.41)*np.exp(-69*age)*np.sin(2*np.pi*age*hz*(1+.66*age))
    write("B_media/water/audio/whitewater.wav", sound*(1+.084*noise(t,.7,5)))


def pawl():
    t = np.arange(RATE//2)/RATE
    rattle = noise(t, 102, 1360)*np.exp(-t*49)
    for hz, gain in [(98,1.1),(187,.66),(242,.50),(572,.3),(1335,.17)]:
        rattle += gain*np.exp(-t*(24+hz*.017))*np.sin(2*np.pi*hz*t)
    write("architecture/belfry/pawl.wav", rattle*(1-np.exp(-t*1300)))


def crystal():
    t = np.arange(3*RATE)/RATE
    tone = noise(t,1400,5500)*.14*np.exp(-2*t)
    for i, hz in enumerate([294,440,587,880,1319,1763,2349,3950]):
        phase = 2*np.pi*hz*t + .11*np.cos(hz*.001*t)
        tone += np.sin(phase)*np.exp(-(1.6+i*.21)*t)/(1+i*.31)
    write("B_media/ice/audio/crystal.wav", tone*(1-np.exp(-6.8*t)))


if __name__ == "__main__":
    pour()
    pawl()
    crystal()
