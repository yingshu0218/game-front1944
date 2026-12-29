"""Rebuild the base infantry takes from CC0 field recordings.
The game ships the finished mix. This utility produces the earlier dry
inputs and will overwrite local rifle takes. See game/assets/WEAPON-AUDIO.txt.
Pass the path of Prepared SFX Library.7z and optionally a directory of mechanical WAVs.
Requires libarchive-c, NumPy and SciPy only when regenerating audio.
"""
from urllib.request import urlopen
from fractions import Fraction
from pathlib import Path
import hashlib
from io import BytesIO
import sys
import warnings

import numpy as np
from scipy.io import wavfile
from scipy import signal
from audio_finish import finish

SR=44100
OUTPUT=Path("game/assets/foley")
SOURCE="cc1ab5a99a0a365105c7c5dd783f4b0b1fe90938114d3ceec53856bfe005f7d6"
# Approximate onsets. Refine in each individual microphone channel.
MARKS={
    'A_42':[.94,5.00], 'A_34':[1.54,6.65],
    'B_24':[1.31,6.73], 'B_16':[.63,6.00],
    'C_28':[.61,3.26,6.02,9.16], 'C_31':[.35,4.42],
    'D_32':[.7,5.65], 'D_24':[.58,3.93],
    'E_25':[.52,4.03], 'E_18':[.38,4.51],
    'G_31':[.31,3.50,6.72], 'G_20':[.34,2.26,5.26],
    'M_21':[1.03,5.02,9.15,14.14], 'M_26':[1.15,6.12,10.75],
    'P_30':[.97,4.38,8.24,11.42,15.09], 'P_16':[.38,5.25,9.05,13.11],
    'T_27':[.95,4.97], 'T_17':[.86,4.25],
    'U_14':[3.57,6.75,10.21,13.29,16.77], 'U_19':[2.62,8.02,12.80],
}


def read_takes(path):
    import libarchive
    with open(path,"rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!=SOURCE:
            raise ValueError("Expected the CC0 Prepared SFX Library archive listed in WEAPON-AUDIO.txt")
    cuts={}
    with libarchive.file_reader(str(path)) as files:
        for e in files:
            name=Path(e.pathname).name.removesuffix('P.wav')
            if name not in MARKS: continue
            with warnings.catch_warnings():
                warnings.simplefilter('ignore',wavfile.WavFileWarning)
                rate,p=wavfile.read(BytesIO(b''.join(e.get_blocks())))
            assert rate==96000 and p.ndim==2
            takes=[]
            for onset in MARKS[name]:
                i=round((onset-.074)*rate)
                pair=p[i:i+rate*2].astype(float)/2147483648.
                for side in pair.T:
                    attack=abs(side[:rate//7])
                    edge=np.argmax(attack>attack.max()*.14)
                    if edge<=120:continue  # Already in the previous report
                    takes.append(side[edge-120:edge-120+rate])
            cuts[name]=np.array(takes,dtype="f4")
    assert cuts.keys()==MARKS.keys()
    return cuts


# Each profile combines an individual attack with a different microphone
# perspective. No pre-recorded burst or loop dictates the cyclic rate.
# name, count, direct, body, distant, speed, low shelf, presence, cutoff,
# early decay, release length, mechanism delay, relative mechanism level
PROFILES=[
    ("Garand",   5,"B_24","U_14","B_16",1.02, .72, .52,11900,.071,.585,.071,.132),
    ("Kar98k",   5,"M_21","M_26","M_26", .88,1.03, .88,13200,.096,.686,.027,.034),
    ("Carbine",  4,"D_32","T_27","D_24",1.17, .23, .38,11200,.052,.422,.055,.149),
    ("MP40",     6,"G_31","G_20","G_20", .94, .41, .35, 8620,.041,.346,.076,.215),
    ("BAR",      5,"E_25","B_24","E_18", .83, .98, .19, 8970,.059,.429,.094,.164),
    ("MG42",     7,"C_28","P_30","C_31",1.08, .48,1.13,12600,.029,.263,.030,.175),
    ("Thompson", 6,"A_42","P_30","A_34", .77,1.18, .14, 6840,.048,.367,.061,.184),
    ("M1919A6",  5,"U_14","C_28","U_19", .74,1.25, .29, 9320,.058,.449,.088,.164),
]
MOVEMENT={
    "clipload1.wav":"1cdc10c50a26834ce7562a5f2925b9aa1118e3bb58a86fea80f34558bf2c5101",
    "clipload2.wav":"a5441641e7e9ede24f3ac311642e06265c6f480e3b1ba4b92c19c81c3a5e4d86",
    "singlebullet1.wav":"422bb2b92072cf8ecb77fda83e70d27bdcb7fa8cee33415ef66985a8cc14dde2",
}
t=np.arange(round(SR*1.25))/SR
rng=np.random.default_rng(6341944)


def mechanisms(folder):
    metal=[]
    for name,digest in MOVEMENT.items():
        if folder:
            b=(folder/name).read_bytes()
        else:
            with urlopen("https://opengameart.org/sites/default/files/"+name,timeout=30) as response:
                b=response.read()
        if hashlib.sha256(b).hexdigest()!=digest: raise ValueError(name)
        rate,x=wavfile.read(BytesIO(b))
        assert rate==SR
        metal.append(x.astype(float)/32768.)
    return metal


def bp(x,lo,hi):
    return signal.sosfilt(signal.butter(3,[lo,hi],fs=SR,btype='bandpass',output='sos'),x)


def unit(x):
    return x/max(np.max(abs(x)),1e-8)


def after(x,delay):
    i=round(SR*delay)
    return np.pad(x[:len(t)-i],(i,0))


def play(x,speed,rate=SR):
    ratio=Fraction(SR/(speed*rate)).limit_denominator(380)
    short=signal.resample_poly(x,ratio.numerator,ratio.denominator)
    out=np.zeros(len(t))
    out[:min(len(t),len(short))]=short[:len(t)]
    return out


def take(takes,key,index,speed):
    group=takes[key]
    x=group[index%len(group)].astype(float)
    # Repair flat tops in the very hot location recordings prior to
    # interpolation. Preserve the shape of the unclipped transients.
    clipped=np.abs(x)>.979
    if np.any(clipped):
        ok=np.flatnonzero(~clipped)
        ii=np.flatnonzero(clipped)
        x[ii]=np.interp(ii,ok,x[ok])
    return play(x,speed,96000)


def export(name,x,dur,peak=.79):
    frames=round(SR*dur)
    x=bp(x,53,16400)[:frames]
    fade=round(SR*min(.072,dur*.20))
    x[-fade:]*=np.cos(np.linspace(0,np.pi/2,fade))**2
    x[:42]*=np.sin(np.linspace(0,np.pi/2,42))**2
    # Mastering the whole short sample to a peak alone makes thin
    # cracks dominate longer sounds. Cap early energy as well.
    gain=min(peak/np.max(abs(x)),.157/max(1e-6,np.sqrt(np.mean(x[:3500]**2))))
    wavfile.write(OUTPUT/(name+".wav"),SR,finish(np.rint(x*gain*32767).astype('<i2'),SR))


def report_bank(takes,metal):
    for k,(name,count,near,body,far,rate,weight,edge,hi,decay,length,latch,lock) in enumerate(PROFILES):
        for i in range(count):
            speed=rate*rng.uniform(.969,1.031)
            initial=take(takes,near,i*2+i//(len(takes[near])//2),speed)
            foundation=take(takes,body,i+1,rate*rng.uniform(.63,.86))
            atmosphere=take(takes,far,i,speed*.94)
            crack=unit(bp(initial,75,hi))
            # Preserve the recorded sound pressure and decay, without
            # adding a repeating bass oscillator to every discharge.
            body_low=unit(bp(foundation,67,385))
            crack+=edge*unit(bp(initial,1680,hi))*.53
            crack+=weight*after(body_low,rng.uniform(.0016,.0048))*.66
            crack*=np.exp(-t/(decay*1.55))
            wall=unit(bp(atmosphere,119,5100))
            # Off-axis returns from the second microphone, not a delayed
            # copy of the dry attack. Rapid weapons get a shorter exit.
            tail=after(wall,rng.uniform(.021,.048))*np.exp(-t/(decay*3.3))
            dry=crack+.44*tail+.13*after(tail,.066)
            # Keep only the short travel of the action during discharge.
            slide=unit(bp(play(metal[k%2],rng.uniform(1.15,1.5)),740,8800))
            dry+=lock*after(slide*np.exp(-t/.033),latch*rng.uniform(.92,1.07))
            # Modest saturation on the loudest muzzle transients only.
            dry=unit(dry)
            export(f"report_{k}_{i}",dry-.13*dry**3,length)
            if i>=2:continue
            cutoff=[2840,3250,2370,2060,2250,4120,1650,2520][k]
            remote=unit(bp(atmosphere,117,cutoff))
            distant=(remote*.82+.31*after(unit(bp(crack,130,cutoff)),.009))
            distant+=.22*after(bp(remote,159,1670),rng.uniform(.063,.105))
            distant*=np.exp(-t/(decay*3.6+.065))
            export(f"far_{k}"+("_b" if i else ""),distant,min(.596,length+.04),.70)
        print(name,count,flush=True)


def handling(metal):
    # A spent en-bloc clip rings once. The hard stop and reloads use
    # recorded mechanical contacts with different speeds and ordering.
    def click(i,speed):
        return unit(bp(play(metal[i],speed),184,10500))
    ring=sum(a*np.sin(2*np.pi*f*t)*np.exp(-t/d)
             for f,d,a in [(1495,.09,.28),(2478,.21,1.),(2491,.17,.64),(3903,.11,.31),(5650,.088,.21)])
    ring*=1.-np.exp(-t/.0013)
    export("enbloc",after(.78*unit(ring)+.49*click(2,1.03),.061),.735,.56)
    export("accent_0",click(0,.84)+.58*after(click(2,1.33),.15),.416,.68)
    export("accent_1",.82*click(1,.68)+.64*after(click(0,1.19),.099),.364,.68)
    for k,(_,_,_,_,_,rate,*_) in enumerate(PROFILES):
        for close in range(2):
            speed=rate*rng.uniform(.90,1.04)
            x=click(close,speed)+.45*after(click(1-close,1.54*speed),.058+.014*k)
            if k in (5,7):
                for j in range(4):
                    x+=.34*after(click(2,rng.uniform(1.1,1.62)),.042*(j+1))
            elif not close:x+=.39*after(click(2,.94*speed),.092)
            export(f"load_{k}_{close}",x,.48,.63)


if __name__=="__main__":
    captures=read_takes(sys.argv[1])
    contacts=mechanisms(Path(sys.argv[2]) if len(sys.argv)>2 else None)
    report_bank(captures,contacts)
    handling(contacts)
