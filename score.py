"""Original score, field ambience, and short interface cues synthesized from oscillators."""
import numpy as np,wave,subprocess
from scipy.signal import butter,sosfilt
from audio_finish import finish
sr=22050
np.random.seed(1944)
def noise(n,f1,f2):
 x=sosfilt(butter(3,[f1,f2],btype="bandpass",fs=sr,output="sos"),np.random.randn(n))
 return x/np.std(x)
def save(name,a,loop=False):
 if loop:
  n=sr;a[:n]=np.linspace(0,1,n)*a[:n]+np.linspace(1,0,n)*a[-n:];a=a[:-n]
 a=np.int16(np.clip(a,-.98,.98)*32767)
 if loop:
  subprocess.run(['ffmpeg','-loglevel','error','-y','-f','s16le','-ar',str(sr),'-ac','1','-i','-','-c:a','libvorbis','-q:a','5','game/assets/'+name+'.ogg'],input=a.tobytes(),check=True)
 else:
  with wave.open('game/assets/'+name+'.wav','w') as w:w.setparams((1,2,sr,0,'NONE',''));w.writeframes(finish(a,sr).tobytes())
t=np.arange(int(1.6*sr))/sr
save("rumble",(.24*noise(len(t),36,108)*np.exp(-3.8*t)+.18*noise(len(t),180,880)*np.exp(-12*t)+.25*np.sin(2*np.pi*(82-21*t)*t)*np.exp(-6*t))*(1-np.exp(-590*t)))
t=t[:int(.13*sr)]
save("press",(.12*noise(len(t),720,1820)+.16*np.sin(1700*t))*np.exp(-47*t))
save("confirm",(.17*np.sin(2*np.pi*440*t)+.07*np.sin(2*np.pi*880*t))*np.exp(-27*t)+.1*noise(len(t),340,720)*np.exp(-56*t))
t=np.arange(33*sr)/sr
# A quiet, diffuse stereo wind. No recurring pitched chirps or gunfire
# baked into the weather. Preserve the mono low end when downmixed.
def wind():
 rng=np.random.default_rng(1241)
 def layer(lo,hi):
  x=sosfilt(butter(3,[lo,hi],fs=sr,output="sos",btype="bandpass"),rng.normal(size=len(t)))
  return x/x.std()
 base=layer(62,325)*.028+layer(470,1320)*.012
 gust=.68+.13*np.sin(t*.38)+.15*np.sin(t*.93)+.08*np.sin(2.72*t)
 channels=[]
 for side in [-1,1]:
  air=layer(760,4250)*.009+layer(201,603)*.013
  breath=.76+.23*np.sin(.78*t+side*.74)+.11*np.cos(2.15*t)
  ch=base*gust+air*breath
  a=np.linspace(0,np.pi*.5,sr)
  ch[:sr]=np.sin(a)*ch[:sr]+np.cos(a)*ch[-sr:]
  channels.append(ch[:-sr])
 pcm=np.rint(np.stack(channels,axis=1)*32768).astype('<i2')
 subprocess.run(['ffmpeg','-loglevel','error','-y','-f','s16le','-ar',str(sr),'-ac','2','-i','-','-c:a','libvorbis','-q:a','4','game/assets/field.ogg'],input=pcm.tobytes(),check=True)
wind()
x=t*0
for j,ch in enumerate([[38,45,53,60],[34,41,50,57],[29,41,48,53],[36,43,52,55],[38,45,53,60],[34,41,50,57],[36,43,52,55],[33,40,52,57]]):
 for i,nn in enumerate(ch):
  a0=4*j+.13*i
  q=t-a0
  freq=440*2**((nn-69)/12.)
  env=np.sin(np.clip(q/1.76,0,1)*np.pi/2)*np.exp(-np.maximum(q-2,0.)*.83)
  x+=.059*env*sum(np.sin(2*np.pi*q*(freq*k+np.sin(q*2.7)*.09)+.6)/k**1.65 for k in range(1,6))
 for i,nn in enumerate([ch[2]+12,ch[3]+12,ch[1]+12]):
  q=t-4*j-[.1,1.62,3.06][i]
  freq=440*2**((nn-69)/12.)
  env=np.sin(np.clip(q/.02,0,1)*np.pi/2)*np.exp(-np.maximum(q,0.)*1.27)
  x+=.093*env*sum(np.sin(2*np.pi*q*(freq*k+.41*k*k))/k**1.52 for k in range(1,5))
save("theme",x,True)
# Soft rolling motor loop. Pitch and volume follow the nearest vehicle.
t=np.arange(5*sr)/sr
phase=2*np.pi*(38*t+.16*np.sin(t*np.pi*1.5)+.055*np.sin(t*np.pi*5))
motor=(.085*np.sin(phase)+.087*np.sin(phase*2+.31)+.046*np.sin(phase*3+.07)+.013*np.sin(phase*5))
a=motor*(.9+.08*np.cos(t*7.85))+.032*noise(len(t),81,251)+.013*noise(len(t),680,1800)
save('motor',a,True)
