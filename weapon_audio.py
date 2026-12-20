"""Rebuild the infantry WAV bank. Needs NumPy, SciPy and either an optional
directory of the four original WAVs or network access to OpenGameArt.
The checked-in WAVs are sufficient to run, test and export the game offline.
"""
import hashlib
import sys
from pathlib import Path
from urllib.parse import quote
from urllib.request import urlopen

import numpy as np
from scipy import signal
from scipy.io import wavfile
from audio_finish import finish
from io import BytesIO

OUTPUT = Path("game/assets/foley")
BASE = "https://opengameart.org/sites/default/files/"
# kurt, Gunshots, CC0. Attacks in samples of the 96 kHz original recordings.
CAPTURES = {
    "magnum": ("22 Magnum.wav", "132a491a1e52c30042cac867ff461fc895c1a31b5420dfff24f5af0f2185d5cc",
               [22671, 90024, 159341]),
    "pistol": ("22 Pistol.wav", "32f12645134c1d8716f84ea984677ba0ae2cceab5fbc7db736c7754c3a9f4ebb",
               [13855, 57417, 91741, 133863, 167576]),
    "powder": ("Black Powder.wav", "495eadf1c1e41a1264ff75f08a58de9004b3f9792391a174d70fc5c796c41744",
               [14184, 80683, 149304, 217216, 282709, 336738]),
    "unk": ("Unkown.wav", "65e22601c25186ca30aac6bf5d6f4220b84d0c7b45e0113cad3e15d36a75f0c1",
            [25585, 221835, 354206, 467305]),
}
SR = 44100
t = np.arange(round(1.25*SR))/SR
rng = np.random.default_rng(530014)
takes = {}


def load_captures(folder):
    for key, (filename, digest, starts) in CAPTURES.items():
        if folder:
            data = (folder / filename).read_bytes()
        else:
            with urlopen(BASE + quote(filename), timeout=30) as response:
                data = response.read()
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError("Unexpected source audio: " + filename)
        rate, raw = wavfile.read(BytesIO(data))
        assert rate == 96000
        if raw.ndim == 2:
            raw = raw.astype(float).mean(axis=1)
        takes[key] = [raw[i-70:i+24000].astype(float) for i in starts]


def band(x, low, high):
    return signal.sosfilt(signal.butter(3, [low, high], fs=SR, btype='bandpass', output='sos'), x)


def peak(x):
    return x / max(1.e-9, abs(x).max())


def crop(key, n, speed, low, high):
    source = takes[key][n % len(takes[key])]
    x = np.interp(t*96000*speed, np.arange(len(source)), source, right=0)
    return peak(band(x, low, high) * np.clip((.245-t*speed)/.042, 0, 1))


def env(decay, attack=.0002):
    return np.exp(-t/decay)*(1-np.exp(-t/attack))


def noise(lo, hi, decay, attack=.0002):
    x = band(rng.normal(size=len(t)), lo, hi)
    return x / x.std() * env(decay, attack)


def shift(x, seconds):
    frames = round(seconds * SR)
    return np.pad(x[:len(t)-frames], (frames, 0))


def modal(freq, decay, sweep=0):
    phase = freq*t + sweep*.013*(1-np.exp(-t/.013))
    return np.sin(2*np.pi*phase)*env(decay)


def action(scale, steel=1.):
    # Short asymmetric hard stops against metal and a damped wooden body.
    ring = sum(modal(f*scale*rng.uniform(.99, 1.01), d)*a for f, d, a in
               [(913, .021, .53), (1721, .018, .45), (3124, .026, .34), (5701, .008, .31)])
    impact = noise(850, 11400, .004) + .53*noise(235, 680, .013) + .46*modal(217*scale, .018, 120)
    return peak(impact+steel*ring)


def tail(x, wall, decay, cutoff):
    # Irregular early returns followed by a band-limited diffuse field.
    ir = noise(125, cutoff, decay, .035) + .52*noise(62, 385, decay*1.18, .062)
    haze = peak(signal.fftconvolve(x, ir)[:len(t)])
    bounce = peak(band(x, 95, cutoff))
    first = wall*rng.uniform(.92, 1.08)
    return shift(bounce, first)-.53*shift(bounce, first*1.67)+.86*shift(haze, first*.65)


def save(name, sound, duration, level=.93):
    x = band(sound, 42, 18500)[:round(SR*duration)]
    x *= np.minimum(1, np.arange(len(x))[::-1]/(.054*SR))
    x[:6] *= np.linspace(0, 1, 6)
    samples = np.round(peak(x)*level*32767).astype('<i2')
    wavfile.write(OUTPUT/(name+'.wav'), SR, finish(samples, SR))


# Name, takes, primary recording, speed, high cut, second layer, pitch,
# weight, low body, decay, first return, ring timing, metal, peak.
PROFILES = [
    ('Garand',  5, 'magnum', .82, 12900, 'unk',    .65, .57, 101, .047, .072, .082, 1.06, .95),
    ('Kar98k',  5, 'powder', .67, 15300, 'magnum', 1.24,.84,  79, .076, .115, .029,  .64, .96),
    ('Carbine', 4, 'pistol', 1.18, 9900, 'magnum', 1.31,.31, 168, .022, .041, .057, 1.37, .91),
    ('MP40',    6, 'pistol', .84,  7700, 'powder', 1.21,.31, 142, .026, .035, .072,  .86, .91),
    ('BAR',     5, 'unk',    .72,  8850, 'magnum', .71, .60,  86, .050, .059, .089,  .61, .93),
    ('MG42',    7, 'magnum', 1.17,15800, 'powder', 1.13,.68, 123, .020, .024, .029, 1.39, .90),
    ('Thompson',6, 'powder', .51,  5140, 'pistol', .67, .51,  92, .029, .048, .064,  .57, .93),
    ('M1919A6', 5, 'unk',    .52, 10900, 'powder', .74, .51,  71, .046, .086, .067,  .74, .93),
]


def reports(k, profile):
    name, count, src, speed, high, layer, pitch, weight, hz, decay, wall, latch, metal, level = profile
    for i in range(count):
        detune = rng.uniform(.967, 1.033)
        raw = crop(src, i+k, speed*detune, 110, high)
        mid = crop(layer, i*3+k+i//2, pitch*rng.uniform(.96, 1.04), 87, high*.83)
        dry = raw + weight*shift(mid, rng.uniform(.0014, .0041))
        body = .6*modal(hz*detune, decay, hz*1.18)+.72*noise(hz*.76, hz*2.1, decay, .0013)
        snap = noise(high*.21, high, .0045)
        dry = dry*env(decay*3.4,.00009)+peak(body)*[.84,.98,.49,.56,.93,.59,.89,1.][k]
        if k == 1:
            dry += .54*shift(peak(snap), .0065) + .34*shift(peak(mid), .018)
        elif k == 5:
            dry += .4*peak(snap) + .26*noise(1300, 4980, .012)
        elif k == 6:
            dry += .5*modal(146*detune, .019, 43)
        elif k == 7:
            dry += .3*shift(peak(mid), .017)
        dry = np.tanh(1.63*dry)
        metal_vol = [.26,.075,.25,.41,.25,.29,.25,.34][k]
        mechanism = action(metal, 1.45 if k in (3,5) else .75)
        dry += metal_vol*shift(mechanism, latch*rng.uniform(.94, 1.05))
        if k in (3,4,5,6,7):
            dry += .13*shift(action(metal*.84), latch*.48)
        air = tail(dry, wall, decay*2.6, min(4200, high*.42))
        wet = dry + [.17,.245,.11,.12,.17,.105,.135,.20][k]*air
        save(f'report_{k}_{i}', wet, min(.90, .265+decay*9), level)
        if i < 2:
            # Two different recordings survive distance filtering for each gun.
            cutoff = [2350, 3090, 1960, 1620, 1780, 3350, 1210, 1980][k]
            far = peak(band(dry, 74, cutoff))
            field = tail(far, wall*1.43, decay*1.6+.115, cutoff*.71)
            far = .83*far+.36*field+.08*shift(far, .21+wall)
            save(f'far_{k}' + ('_b' if i else ''), far, .70+decay*5, .82)
    print(name, count, flush=True)


def mechanical():
    # Ejected spring clip with two close beating modes and a short second contact.
    ping = sum(a*modal(f, d) for f,d,a in [(1495,.095,.35),(2478,.23,1.),(2491,.17,.64),
                   (3903,.114,.49),(5650,.089,.29),(6774,.048,.24)])
    clip = .35*action(1.35)+shift(.75*peak(ping),.009)+shift(.16*peak(ping),.048)
    save('enbloc', shift(clip, .059)+shift(.15*action(1.64), .478), .87, .71)
    for closing in (0, 1):
        scrape = noise(496, 6320, .044, .013)*(.7+.3*np.sin(t*460))
        bolt = .59*action(1.12 if closing else .68)+.37*shift(scrape, .016)
        bolt += shift(action(.74 if closing else 1.21), .084 if closing else .133)
        bolt += shift(.41*action(.52), .112 if closing else .169)
        save(f'accent_{closing}', bolt, .335, .84)
    for k, profile in enumerate(PROFILES):
        scale = profile[-2]
        for closing in (0, 1):
            lock = action(scale, .71) + shift(.49*action(.8*scale), .027+.003*k)
            bed = noise(280, 4750, .069, .036)
            if k in (5, 7):
                for j in range(6):
                    bed += shift(.57*action(1.3+.07*j), j*(.026 if k==5 else .047))
            elif k in (0, 1):
                bed += shift(.62*action(1.53), .069)
                if k == 1:
                    bed += shift(.55*action(.78), .116)
            if closing:
                sound = .32*bed+shift(lock,.068)+shift(.65*action(scale*.82),.147+.009*k)
            else:
                sound = .63*lock+.39*shift(bed,.055)
            save(f'load_{k}_{closing}', sound, .425, .77)


if __name__ == "__main__":
    load_captures(Path(sys.argv[1]) if len(sys.argv) > 1 else None)
    for index, row in enumerate(PROFILES):
        reports(index, row)
    mechanical()
