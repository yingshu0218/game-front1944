"""Generate original game sound effects using noise, percussion envelopes,
resonators, a short virtual alley and a distant wash. No external recordings.
Run from the root of the source archive with numpy and scipy installed."""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io.wavfile import write
folder=Path('game/assets/foley')
folder.mkdir(exist_ok=True)
sr=32000
rng=np.random.default_rng(4117029)
t=np.arange(int(1.05*sr))/sr
def filterbank(a,f,k='bandpass',n=2):
 return signal.sosfilt(signal.butter(n,f,k,fs=sr,output='sos'),a)
def dust(lo,hi):
 a=filterbank(rng.standard_normal(len(t)),[lo,hi])
 return a/np.std(a)
def env(fade,on=.0004):
 return np.exp(-t/fade)*(1.-np.exp(-t/on))
def shift(x,dt):
 n=int(dt*sr)
 return np.pad(x[:len(x)-n],(n,0))
def note(f,decay,sweep=0):
 return np.sin(2*np.pi*(f*t+sweep*.015*(1-np.exp(-t/.015))))*env(decay,.00018)
def output(name,x,dur,gain=.96):
 x=filterbank(x,44,'highpass',2)[:round(dur*sr)]
 x*=np.minimum(1,np.arange(len(x))[::-1]/(sr*.058))
 x*=gain/max(abs(x))
 write(folder/(name+'.wav'),sr,(32762*x).round().astype('<i2'))
def room(x,space):
 # Short irregular side-wall returns and a diffuse, low-passed tail.
 early=0.
 for j,dt in enumerate([.027,.049,.081,.139,.202,.298]):
  early+=shift(filterbank(x,4800-490*j,'lowpass'),dt*rng.uniform(.91,1.08))*(.245-.033*j)*(-1 if j in (1,2,4) else 1)
 impulse=(dust(104,2290)+.34*dust(73,442))*env(space,.061)
 impulse/=np.linalg.norm(impulse)
 late=signal.fftconvolve(x,impulse)[:len(x)]
 return early+.132*late
def glint(v):
 metallic=sum(rng.uniform(.35,1.)*note(v*f*rng.uniform(.992,1.01),d) for f,d in [(760,.018),(1380,.047),(2763,.022),(3731,.024),(6319,.010)])
 return .42*metallic+dust(1000,9550)*env(.0055)+.46*dust(240,680)*env(.016)
def foley(key,flavour):
 # All values below are abstract synthesis and mix settings.
 low,body,crack,air,decay,tail,shape,ring,slap=flavour
 f=low*rng.uniform(.965,1.035)
 impact=1.35*note(f,decay,2.41*f)+.77*note(f*1.41,.016,2.*f)+.35*note(f*.61,.067,1.2*f)
 impact+=dust(54,2.1*f)*env(decay*1.56,.002)*.98
 snap=.89*note(crack,.003,crack*2.7)+dust(crack,12650)*env(.0058,.000083)*1.31
 bark=dust(body*.67,body*1.9)*env(.019,.00032)+dust(body*1.43,crack*2.8)*env(.022,.00044)*.73
 airband=dust(245,6450)*env(.0122,.00021)+dust(160,1340)*env(.053,.003)*.41
 core=impact*shape+snap*air+shift(bark,.0013)+.61*airband
 core+=shift(core,slap*rng.uniform(.89,1.1))*.35
 core=np.tanh(core*.59)
 core+=shift(glint(ring),.031*rng.uniform(.8,1.2))*.205
 core+=shift(glint(ring*.64),.068)*.098
 echo=room(core,tail)
 out=np.tanh(core*.91+echo*.84)
 output(key,out,.95 if tail>.2 else .67)
 return out
# Separate sound designs with several variations to avoid identical transients.
shapes=[
 (103,526,1680,1.4,.035,.23,1.01,1.08,.010),
 (78,346,1075,1.72,.048,.29,1.36,.74,.018),
 (146,655,2140,1.05,.026,.173,.72,1.34,.005),
 (162,720,2450,1.27,.018,.128,.64,1.38,.009),
 (118,392,1450,1.37,.024,.195,.98,.89,.013),
 (92,405,2320,1.63,.028,.182,1.05,1.19,.006),
 (131,482,1520,.94,.024,.123,1.13,.91,.012),
 (81,295,1110,1.18,.032,.192,1.31,.72,.016)]
for k,shape in enumerate(shapes):
 for v in range(3):
  a=foley('report_%d_%d'%(k,v),shape)
  if v==0:
   a=filterbank(a,1750,'lowpass',3)
   a=.53*a+room(a,.242)
   output('far_'+str(k),a,.88,.84)
for n in range(2):
 g=glint(.98-.3*n)+shift(.79*glint(.66+.24*n),.041-.024*n)
 g+=shift(dust(635,4900)*env(.048,.014),.018)*.35
 g+=shift(glint(.86+n*.27),.122-.052*n)*.37
 output('accent_'+str(n),np.tanh(.57*g),.306)
for n in range(2):
 cloth=.61*dust(240,3000)*env(.086,.024)+.4*dust(90,751)*env(.077,.006)
 hit=note(79+21*n,.060,168)+dust(72,200)*env(.076)
 output('fall_'+str(n),np.tanh(.44*(cloth+shift(hit,.038)+shift(cloth*.63,.132))),.553)

# Two original cinematic voices for the plaza. Separate RNG keeps all other
# mixes reproducible, including when a single profile is revised.
def two_voices(full, take):
    global rng
    rng=np.random.default_rng(128051+take*17+201*int(full))
    warp = rng.uniform(.965,1.04)
    def reed(freq,release,sweep=0):
        return note(freq*warp, release, sweep)
    def texture(lo,hi,release,rise):
        return dust(lo,hi)*env(release,rise)
    if full:
        # Rounded lower layer, tearing paper, a moving midband and airy wash.
        low = 1.24*reed(81,.045,178)+.58*reed(118,.029,153)+.43*texture(58,167,.055,.003)
        bark = texture(220,800,.029,.0004)+.79*texture(580,1700,.017,.00017)
        tooth = .84*texture(2520,10020,.006,.00008)+.54*texture(1570,6020,.026,.00046)
        coarse = texture(350,4620,.052,.003)*(.62+.25*np.sin(2*np.pi*(44*t+18*t*t))+.1*reed(119,.083))
        dry = 1.2*low+.91*bark+tooth+coarse
        dry = np.tanh(.68*(dry-.44*shift(dry,.0041*warp)+.24*shift(dry,.0097)))
        dry += shift(.17*glint(.68*warp),.025)+shift(.13*texture(1870,4310,.026,.003),.047)
        reflections=room(dry,.216)+shift(.117*filterbank(dry,3100,'lowpass'),.124*warp)
        tail=.87
    else:
        # Shorter, hollow knock and a lightly pitched, bright trailing clink.
        low = .87*reed(159,.016,215)+.59*reed(243,.011,256)+.47*texture(109,275,.020,.001)
        bark = texture(520,1510,.012,.00031)+.85*texture(1190,3300,.008,.00023)
        edge = 1.17*texture(3450,11200,.0037,.00006)+.62*reed(2100,.0017,1150)
        dry = low+bark+edge+.46*texture(245,4900,.009,.00014)
        dry = np.tanh(.77*(dry+.45*shift(dry,.0028*warp)))
        tick=glint(1.43*warp)*.44+.22*texture(710,2890,.012,.00035)
        dry+=shift(tick,.032*warp)+shift(glint(.91*warp)*.122,.062*warp)
        reflections=.61*room(dry,.139)+.15*shift(filterbank(dry,4660,'lowpass'),.061*warp)
        tail=.62
    out=np.tanh(.98*dry+.86*reflections)
    k=5 if full else 3
    output('report_%d_%d'%(k,take),out,tail,.93)
    if take==0:
        diffuse=filterbank(dry,1270 if full else 2090,'lowpass',3)
        diffuse=diffuse*.42+room(diffuse,.247 if full else .154)
        diffuse+=.15*shift(diffuse,.124 if full else .079)
        output('far_'+str(k),diffuse,.98 if full else .76,.82)
for layer in [False,True]:
    for take in range(5):two_voices(layer,take)

# Cinematic bass impacts for the two rigs. All sources are synthesised.
rng=np.random.default_rng(411004)
t=np.arange(int(2.23*sr))/sr
for n in range(2):
    low=note(58+9*n,.151,87)+.61*note(94+7*n,.082,127)+.32*dust(57,198)*env(.15,.006)
    core=dust(270,1660)*env(.041)+.86*dust(1880,9570)*env(.018,.0002)
    kick=np.tanh(.94*(low+core+.35*dust(94,510)*env(.09,.002)))
    late=room(kick,.361)+shift(filterbank(kick,1320,'lowpass'),.246)*.13
    drum=kick+.83*late+.12*shift(glint(.53),.14)
    output('steel'+str(n),np.tanh(drum),1.81,.85)
    if n==0:
        output('valley',filterbank(drum+room(drum,.44),830,'lowpass'),2.1,.82)
debris=sum(shift(.35*dust(790,6220)*env(.014),rng.uniform(.016,.32)) for _ in range(7))
output('bloom',np.tanh(.76*kick+.64*dust(93,458)*env(.101,.004)+.81*late+debris*.54),1.68,.78)

# Close passes, grit, and a short outdoor report for the thrown items.
# These have no fixed tempo. The mixer triggers them from actual contacts.
rng=np.random.default_rng(1937812)
for i in range(2):
    impulse=dust(750,11200)*env(.006,.00008)+.67*note(440+i*190,.009,880)
    air=signal.chirp(t,2450-i*250,.17,530)*.23+dust(930,5600)*.24
    air*=np.exp(-((t-.052-i*.013)/.036)**2)
    output('pass'+str(i),np.tanh(.94*impulse+air+room(impulse,.105)*.6),.33,.79)
    grit=dust(2200,10300)*env(.009,.0001)+dust(360,2200)*env(.028,.001)*.5
    taps=sum(shift(dust(1000,4600)*env(.004),rng.uniform(.016,.14))*.25 for k in range(6))
    chip=grit+taps+(.41*glint(.54) if i else .71*note(153,.035,149))
    output('chip'+str(i),np.tanh(chip+.57*room(chip,.09)),.31,.86)
    bass=note(75+9*i,.095,118)+.58*dust(57,225)*env(.139,.004)
    head=dust(294,3400)*env(.03,.00017)+dust(1740,10200)*env(.009)
    snap=np.tanh(bass+1.23*head+.65*dust(115,831)*env(.084))
    echo=room(snap,.316)+.22*shift(filterbank(snap,1900,'lowpass'),.17+i*.043)
    gravel=sum(shift(grit,rng.uniform(.09,.56))*.095 for k in range(11))
    output('grenade'+str(i),np.tanh(snap+echo+gravel),1.52,.9)
tap=.75*note(345,.025,301)+.36*glint(.62)+dust(377,2400)*env(.021)*.69
output('clink',np.tanh(tap+room(tap,.129)*.56),.36,.91)

# Cloth snap and a damped knock, separate from the later ground contact.
# The second variant carries a short leather strap / buckle aftersound.
rng=np.random.default_rng(482013)
for i in range(2):
    cloth=.69*dust(960,6100)*env(.009,.00018)+.41*dust(487,2320)*env(.025,.001)
    mass=note(96+23*i,.035,114)+.73*dust(125,431)*env(.021,.0008)
    kit=shift(.41*dust(460,2560)*env(.017)+.22*glint(.42),.047) if i else .0
    sound=np.tanh(.76*mass+.85*cloth+kit+.13*shift(dust(260,980)*env(.026),.078))
    output('fabric'+str(i),sound+.21*room(sound,.083),.235,.91)

# Parallel layers for the combat mix. Keep reflected sound separate from
# the first transient so that its bearing and level can change with the view.
rng=np.random.default_rng(490615)
t=np.arange(int(1.6*sr))/sr
weight=note(69,.085,98)+.48*note(116,.043,181)+.82*dust(58,257)*env(.058,.002)
latch=shift(.29*glint(.72)+.18*dust(350,1560)*env(.014),.058)
output('film_press',np.tanh(weight*.94)+latch,.36,.9)
for i,(first,decay) in enumerate([(.136,.262),(.053,.179)]):
    # Hedges scatter the return. Stone has an earlier, harder slap with
    # two strong reflections over a softer, band-limited decay.
    hit=dust(180,1680+i*2200)*env(.022,.0005)+.85*dust(83,392)*env(.054)
    slap=sum(shift(hit,rng.uniform(.92,1.08)*d)*g for d,g in
             ([(.011,.15),(.088,-.09),(.196,.08)] if not i else [(.0,.56),(.05,-.31),(.143,.16)]))
    wash=(dust(131,870)+.67*dust(76,355)+.31*dust(460,2180))*env(decay,.036)
    tail=slap+.56*room(hit,decay)+.49*wash
    output('film_tail'+str(i),shift(np.tanh(tail),first),1.38 if not i else 1.04,.84)
# A wet smack, a loose spray, then individual drops falling back.
splash=dust(628,8700)*env(.024,.00012)+.77*note(168,.025,426)
splash+=.45*dust(120,1400)*env(.051,.004)+.37*dust(1900,12600)*env(.051,.023)
for _ in range(33):
    f=rng.uniform(630,3100)
    drop=note(f,rng.uniform(.002,.012),-.38*f)+.35*dust(1000,6200)*env(.006)
    splash+=shift(drop,rng.uniform(.041,.29))*rng.uniform(.04,.25)
output('film_water',np.tanh(.79*splash),.36,.88)

# Quiet lap and trickle at the edge of the thaw. Crossfade the last
# quarter second over the beginning to loop without a click.
rng=np.random.default_rng(490728)
n=4*sr
over=sr//4
t=np.arange(n+over)/sr
brook=dust(175,1250)*.46+dust(580,4900)*.23+dust(3700,9400)*.073
brook*=.78+.11*np.cos(t*6)+.07*np.sin(t*17)+.08*np.sin(t*3)
for i in range(288):
    f=rng.uniform(490,2450)
    decay=rng.uniform(.005,.032)
    a=int(rng.uniform(.0,n+over))
    u=t[:min(len(t)-a,int(sr*decay*6))]
    bubble=np.sin(2*np.pi*f*u*(1.+2.8*u))*(1.-np.exp(-u/.001))*np.exp(-u/decay)
    brook[a:a+len(u)]+=bubble*rng.uniform(.23,1.28)
fade=np.linspace(.0,np.pi*.5,over)
brook[:over]=brook[:over]*np.sin(fade)+brook[n:]*np.cos(fade)
write(folder/'film_brook.wav',sr,(brook[:n]/max(abs(brook))*25500).round().astype('<i2'))
