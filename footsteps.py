"""Generate the close camera foley. No external audio needed."""
from pathlib import Path
import numpy as np
from scipy.signal import butter,sosfilt
import wave
from audio_finish import finish
rate=32000
rng=np.random.default_rng(180644)
def band(t,lo,hi):
 noise=sosfilt(butter(3,[lo,hi],fs=rate,output='sos',btype='bandpass'),rng.standard_normal(len(t)))
 return noise/max(noise.std(),1e-8)
def hum(t,start,length,attack):
 a=np.maximum(0,t-start)
 return (1-np.exp(-a/attack))*np.exp(-a/length)
def save(name,v):
 with wave.open(str(Path('game/assets',name+'.wav')),'wb') as f:
  f.setparams((1,2,rate,0,'NONE',''))
  f.writeframes(finish((v/np.max(np.abs(v))*29200).astype('<i2'), rate).tobytes())
for k in range(3):
 t=np.arange(int(rate*.34))/rate
 v=band(t,84,310)*hum(t,.011,.029,.004)*.67
 v+=np.sin(2*np.pi*t*(116-163*t))*hum(t,.018,.036,.004)*.63
 v+=band(t,460,1600)*hum(t,.029,.047,.003)*.28
 v+=band(t,860,4700)*hum(t,.058,.068,.011)*.27
 v+=band(t,255,620)*hum(t,.088,.034,.002)*.195
 for i in range(10):
  v+=band(t,1800,4100)*hum(t,rng.uniform(.012,.153),.016,.002)*rng.uniform(.02,.12)
 save('step'+str(k),v)
t=np.arange(int(rate*.52))/rate
v=band(t,235,2200)*(hum(t,0,.115,.045)+.72*hum(t,.13,.087,.033))*.28
v+=band(t,110,440)*hum(t,.07,.159,.048)*.2
v+=band(t,900,5200)*hum(t,.134,.074,.009)*.14
save('rustle',v)
