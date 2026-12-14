"""Generate the game's short, layered action cue from noise and percussion."""
import numpy as np,wave
from scipy.signal import butter,sosfilt
sr=22050
rng=np.random.default_rng(7466)
t=np.arange(int(.53*sr))/sr
def band(a,b):
 x=sosfilt(butter(3,[a,b],btype="bandpass",fs=sr,output="sos"),rng.standard_normal(len(t)))
 return x/np.std(x)
x=(.21*band(1200,7100)*np.exp(-115*t)+.21*band(280,1570)*np.exp(-42*t)+.18*band(105,330)*np.exp(-20*t)+.12*np.sin(2*np.pi*t*(290-790*t))*np.exp(-24*t))*(1-np.exp(-4200*t))
x+=sum(np.roll(x,int(sr*n))*.18 for n in [.058,.103,.117,.186])
with wave.open('game/assets/beat.wav','w') as w:
 w.setparams((1,2,sr,0,'NONE',''))
 w.writeframes((np.tanh(x*1.68)*31000).astype('<i2').tobytes())
