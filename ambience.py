"""Generate original stereo weather and close fire beds using filtered noise.
Run from the folder containing game/ before importing in Godot.
"""
import numpy as np, wave, subprocess
from pathlib import Path
from scipy.signal import butter,sosfilt
sr=32000
out=Path('game/assets')
r=np.random.default_rng(9056)
def band(n,low,high):
    v=sosfilt(butter(3,[low,high],btype='bandpass',fs=sr,output='sos'),r.standard_normal(n))
    return v/v.std()
def loop(name,stereo):
    w=np.linspace(0,np.pi/2,sr)[:,None]
    stereo[:sr]=np.sin(w)*stereo[:sr]+np.cos(w)*stereo[-sr:]
    x=np.int16(np.tanh(stereo[:-sr])*32730)
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','s16le','-ar',str(sr),'-ac','2','-i','-','-c:a','libvorbis','-q:a','3.6',str(out/(name+'.ogg'))],input=x.tobytes(),check=True)
    print(name, np.sqrt(np.mean((x.astype('d')/32768)**2)))
def sprinkle(v,rate,rel,bright,short):
    for i in range(int(len(v)*rate/sr)):
        pan=r.uniform(.09,1.48)
        length=r.uniform(.011,.064)
        n=int(sr*length)
        beginning=r.integers(0,len(v)-n)
        t=np.arange(n)/sr
        tone=r.uniform(720.,4270.) if bright else r.uniform(323.,1784.)
        q=(.66*r.standard_normal(n)+np.sin(np.pi*2*t*tone*(1.+t*12))*.42)
        q*=np.exp(-t*(5.6 if short else 3.2)/length)*(1-np.exp(-t*3100))
        v[beginning:beginning+n]+=rel*r.uniform(.09,1.)**2*q[:,None]*np.array([np.cos(pan),np.sin(pan)])
nt=sr*29
t=np.arange(nt)/sr
distant=band(nt,41,194)*(.049+.023*np.cos(t*1.25))
v=np.zeros((nt,2))
for k in range(2):
    v[:,k]=(.027*band(nt,950,6300)+.034*band(nt,295,1845))*(.96+.12*np.sin(.63*t)+.18*np.cos(t*1.71+k*.82))+distant*.55
for onset in (3.15,15.3,21.5):
    q=np.maximum(t-onset,0.)
    v+=((1-np.exp(-q*6.))*np.exp(-q*.864)*(.194*band(nt,32,89)+.063*band(nt,110,412))*np.maximum(.17,.61+.33*np.cos(9.*q)))[:,None]
sprinkle(v,265,.159,True,False)
loop('shower',v)
nt=sr*16
t=np.arange(nt)/sr
v=np.zeros((nt,2))
swell=.049*band(nt,59,248)*(.84+.16*np.sin(t*5.81)+.13*np.cos(t*1.717))
for k in range(2):
    v[:,k]=swell+.026*band(nt,185,701)+.013*band(nt,983,3578)
sprinkle(v,96,.31,False,True)
sprinkle(v,14,.46,True,True)
loop('hearth',v)
n=int(.366*sr)
t=np.arange(n)/sr
x=(.186*band(n,74.,375.)+.11*band(n,1270.,5383.))*np.exp(-24.*t)*(1-np.exp(-237.*t))
x+=.089*band(n,431.,1480.)*np.exp(-((t-.078)/.044)**2)
v=np.zeros((n,2))
sprinkle(v,115,.51,True,False)
x+=v.mean(axis=1)*np.exp(-t*9.)
with wave.open(str(out/'wetstep.wav'),'wb') as w:
    w.setparams((1,2,sr,0,'NONE',''))
    w.writeframes((np.tanh(x)*32500).astype('<i2').tobytes())
