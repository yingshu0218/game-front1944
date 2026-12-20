"""Generate the non-weapon effects and shared reflections.
See weapon_audio.py for individual firearm samples. Uses numpy and scipy."""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io.wavfile import write
from audio_finish import finish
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
 write(folder/(name+'.wav'),sr,finish((32762*x).round().astype('<i2'),sr))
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
# Preserve the original state before the two fall sounds.
rng.bit_generator.state = dict(bit_generator="PCG64", state=dict(
    state=243463001482046541368740555958667532446,
    inc=176605844779607661843644569667351767385), has_uint32=0, uinteger=0)
for n in range(2):
 cloth=.61*dust(240,3000)*env(.086,.024)+.4*dust(90,751)*env(.077,.006)
 hit=note(79+21*n,.060,168)+dust(72,200)*env(.076)
 output('fall_'+str(n),np.tanh(.44*(cloth+shift(hit,.038)+shift(cloth*.63,.132))),.553)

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
    # A moving turbulent wake and a short broadband shock, without a
    # pitched whistle on every pass. The path controls lateral position.
    front=dust(740,7300)*env(.0036,.00045)+.45*dust(225,810)*env(.011,.0016)
    near_air=dust(530,2870)*np.exp(-((t-.034)/.022)**2)
    wake=dust(170,1240)*np.exp(-((t-.064-.013*i)/.037)**2)
    whoosh=.21*near_air+.19*wake+shift(front,.014+.009*i)
    output('pass'+str(i),whoosh+.35*room(front,.094),.285,.65)
    rng_impact=np.random.default_rng(42003+i)
    taps=sum(shift(dust(1100,5440)*env(.006),rng_impact.uniform(.013,.203))*
             rng_impact.uniform(.076,.23) for k in range(9))
    grit=(.68*dust(1630,7990)*env(.008)+dust(420,2700)*env(.016,.001))
    if i:
        # Stone chips scatter outwards after the first hard contact.
        chip=grit+1.33*taps+.35*dust(780,1680)*env(.025)+.12*glint(.48)
    else:
        chip=.53*grit+.52*taps+1.16*dust(107,507)*env(.022,.0013)
        chip+=.32*dust(930,3760)*env(.039,.009)
    output('chip'+str(i),chip+.42*room(chip,.086),.316,.70)
    bass=note(75+9*i,.095,118)+.58*dust(57,225)*env(.139,.004)
    head=dust(294,3400)*env(.03,.00017)+dust(1740,10200)*env(.009)
    snap=np.tanh(bass+1.23*head+.65*dust(115,831)*env(.084))
    echo=room(snap,.316)+.22*shift(filterbank(snap,1900,'lowpass'),.17+i*.043)
    gravel=sum(shift(grit,rng.uniform(.09,.56))*.095 for k in range(11))
    output('grenade'+str(i),np.tanh(snap+echo+gravel),1.52,.9)
# The wood splinter is followed by a dull, resonant knock and several
# fibres snapping. Brush just rustles. Neither uses a stone ricochet.
wood=dust(500,3660)*env(.009)+.85*dust(205,630)*env(.023,.001)
wood+=.22*note(378,.025)+.34*note(184,.019)+.12*note(704,.011)
wood+=sum(shift(dust(1270,7370)*env(.006),d)*a for d,a in
          [(.017,.54),(.035,.37),(.042,.31),(.091,.10),(.134,.09)])
output('wood',wood+.25*room(wood,.098),.282,.73)
leaves=sum(shift(dust(1150,7880)*env(.024,.005),d)*a for d,a in
           [(.002,.51),(.016,.53),(.051,.33),(.097,.32),(.146,.19)])
output('brush',leaves+.29*dust(420,1940)*env(.05,.012),.316,.53)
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
weight=dust(65,221)*env(.068,.003)+.54*dust(160,460)*env(.031,.002)
latch=shift(.29*glint(.72)+.18*dust(350,1560)*env(.014),.058)
output('film_press',weight+.29*latch,.292,.68)
for i,(first,decay) in enumerate([(.136,.262),(.053,.179)]):
    # Hedges scatter the return. Stone has an earlier, harder slap with
    # two strong reflections over a softer, band-limited decay.
    hit=dust(180,1680+i*2200)*env(.022,.0005)+.85*dust(83,392)*env(.054)
    slap=sum(shift(hit,rng.uniform(.92,1.08)*d)*g for d,g in
             ([(.011,.15),(.088,-.09),(.196,.08)] if not i else [(.0,.56),(.05,-.31),(.143,.16)]))
    wash=(dust(131,870)+.67*dust(76,355)+.31*dust(460,2180))*env(decay,.036)
    tail=slap+.46*room(hit,decay)+.69*wash
    output('film_tail'+str(i),shift(tail,first),1.38 if not i else 1.04,.84)
