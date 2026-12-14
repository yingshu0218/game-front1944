"""Original procedural diorama. Run from the build directory (NumPy, SciPy, Pillow)."""
import math,random,struct,json,os
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter, zoom, distance_transform_edt
from PIL import Image,ImageDraw
from math import sin,cos,pi
out=Path('game/assets')
r=random.Random(44)
R=r.uniform
C=r.choice
rng=np.random.default_rng(44)
solid=[];shelter=[];trees=[];hedges=[];walls=[];houses=[];blots=[]
def block(x,z,w,d):
 solid.append([x,z,w,d])
def wall(x,z,l,side=False):
 walls.append((x,z,l,side))
 shelter.append([x,z,0.9 if side else l,l if side else .9])
def home(x,z,w=8,d=6,h=5,typ=0):
 houses.append((x,z,w,d,h,typ));block(x,z,w+.65,d+.65)
def grove(x,z,s=1):trees.append((x,z,s))
def hedge(x1,z1,x2,z2):
 hedges.append((x1,z1,x2,z2))
 x=(x1+x2)/2;z=(z1+z2)/2
 shelter.append([x,z,abs(x2-x1)+1.2,abs(z2-z1)+1.2])
 for i in range(int(math.hypot(x1-x2,z1-z2)/12)):
  a=R(.02,.98)
  grove(x1+(x2-x1)*a+R(-1,1),z1+(z2-z1)*a+R(-1,1),R(.46,1.04))
# Village
home(8,-13,15,8.5,6.6,2)
home(-9,-12,8,7.5,5.6)
home(-21,-10,8.5,6,6.4)
home(-16,-23,10,5.4,3.8,1)
home(24,-11,8,6,4.7)
home(16,-26,9,6.4,5.8)
home(27,-24,8,6,3.8,1)
home(-29,10,9,6,4.4)
home(-15,12,9,7,5.4)
home(2,12,8,7,5.9)
home(14,11,7,5,4.8)
home(24,16,6.7,7,3.5,1)
home(0,25,11,6,3.7,1)
home(-18,26,8.4,5.5,5)
for w in [(-19,-5,13),(-24,-20,7,1),(17,-17,9,1),(-7,16,12,1),(-19,18,12),(9,20,10),(19,7,9),(30,-10,8,1),
          (-12,-58,11,1),(-32,-55,13),(15,69,14),(33,58,8,1),(-35,14,9,1)]:wall(*w)
# Orchard & railway station
home(-35,-67,12,7,4.5,1);home(-11,-73,8,6,4.4);home(-41,-58,5.3,4,3.4)
for x in [-42,-36,-30,-24,-18]:
 for z in [-91,-83,-76]:
  if x < -27 and z==-76:continue
  grove(x+R(-.7,.7),z+R(-.7,.7),R(.53,.75))
home(27,73,15,6.5,5.5,3);home(6,72,8,6,3.7,1)
home(43,60,8,6,4.4)
for x,z in [(-85,48),(78,-54),(101,58),(-112,-72),(-130,88),(139,-78),(-69,-128),(82,122),(-14,148),(70,153),(163,10),(-196,-30)]:
 home(x,z,10,6,4.8,1)
 home(x+R(10,14),z+R(7,14),8,5.5,4.6)
 wall(x,z+6,10)
for x,z,s in [(-26,18,1.2),(-3,-8,1.1),(26,8,.95),(-17,-15,.7),(-8,26,1),(18,26,1),(33,-24,.9),(7,20,.75),(-10,6,1.1),(-39,6,1.12),(31,-6,1.12),(-22,-45,1.15),(-3,-67,1),(12,65,.93),(43,69,1.4)]:grove(x,z,s)
for x,z,l,d in [(-140,-28,66,0),(-62,-33,34,0),(-39,-45,25,0),(-5,-41,52,0),(63,-38,75,0),(-138,33,45,0),(-77,36,49,0),(-19,43,30,0),(28,35,38,0),(78,36,40,0),(-149,-83,44,0),(-90,-84,38,0),(3,-86,52,0),(74,-88,60,0),(-143,64,46,0),(-64,65,58,0),(55,68,64,0),(-72,-78,36,1),(-69,-30,20,1),(-50,16,13,1),(53,8,20,1),(57,-80,36,1),(72,45,20,1),(117,-77,28,1),(-126,42,18,1),(-102,-68,30,1),(-93,45,17,1),(-58,92,28,1),(41,86,42,1),(-112,89,21,1)]:
 hedge(x,z,x+l*(1-d),z+l*d)
for i in range(230):
 x,z=R(-211,212),R(-172,165)
 if abs(x)>146 or abs(z)>100:
  for j in range(2):grove(x+R(-5,5),z+R(-4,4),R(.76,1.4))
for i in range(95):
 x,z=R(-145,145),R(-106,106)
 if abs(z)<11 or abs(x)<32 or 77<z<89:continue
 grove(x,z,R(.52,1.12))
# Static geometry batches. All triangles get flat normals and per-vertex tints.
pieces=[];faces=[];colors=[]
def tone(c,a=1.):
 if type(c)==str:c=bytes.fromhex(c)
 return tuple(min(255,max(0,int(ch*a))) for ch in c)
def tri(a,b,c,col):
 faces.append((a,b,c));colors.append(col)
def quad(a,b,c,d,col):
 tri(a,b,c,col);tri(a,c,d,col)
def box(x,y,z,w,h,d,col,ang=0,shade=True):
 c=cos(ang);s=sin(ang);u=w*.5*c;v=w*.5*s;m=d*.5*c;n=d*.5*s
 pts=[(x-u+n,y,z-v-m),(x+u+n,y,z+v-m),(x+u-n,y,z+v+m),(x-u-n,y,z-v+m)]
 a,b,e,f=pts;g,j,k,l=[(i,y+h,t) for i,_,t in pts]
 if y>=.02:quad(a,b,e,f,tone(col,.72))
 quad(a,g,j,b,col);quad(e,k,l,f,col)
 quad(b,j,k,e,tone(col,.91));quad(f,l,g,a,tone(col,.91))
 quad(g,l,k,j,tone(col,1.06) if shade else col)
def rod(p,q,rad,top,col,n=6):
 x,y,z=p;X,Y,Z=q
 t=math.hypot(x-X,z-Z)
 a=math.atan2(Z-z,X-x);b=math.atan2(Y-y,t)
 u,v,w=-sin(a),0,cos(a)
 i,j,k=-sin(b)*cos(a),cos(b),-sin(b)*sin(a)
 def pt(x,y,z,r,theta):
  g=r*sin(theta);h=r*cos(theta)
  return (x+u*g+i*h,y+v*g+j*h,z+w*g+k*h)
 for s in range(n):
  t0=2*pi*s/n;t1=t0+2*pi/n
  A=pt(x,y,z,rad,t0);B=pt(x,y,z,rad,t1);D=pt(X,Y,Z,top,t0);E=pt(X,Y,Z,top,t1)
  quad(A,B,E,D,col)
  if top>0:tri(D,E,q,col)
def tuft(x,y,z,w,h,d,col,n=5,noise=.23):
 ring=[];o=R(0,pi)
 for j in range(n):
  a=2*pi*j/n+o
  k=R(1-noise,1+noise)
  ring.append((x+w*cos(a)*k,y+h*R(-.38,.38),z+d*sin(a)*k))
 a=(x+R(-.3,.3)*w,y+h,z+R(-.25,.25)*d);b=(x,y-h,z)
 for j in range(n):
  tri(ring[j-1],a,ring[j],tone(col,R(.89,1.14)))
  tri(ring[j-1],ring[j],b,tone(col,R(.72,.93)))
def flush(name):
 if not faces:return
 pieces.append((name,np.array(faces,np.float32),np.array(colors,np.uint8)))
 faces.clear();colors.clear()
def gable(x,z,w,d,h,rise,col,wallc,tiled=True):
 L=x-w/2;U=x+w/2;F=z-d/2;B=z+d/2
 tri((L,h,B),(L,h+rise,z),(L,h,F),wallc);tri((U,h,F),(U,h+rise,z),(U,h,B),wallc)
 for s in [1,-1]:
  a=(L-.35,h+rise,z);b=(U+.35,h+rise,z);c=(U+.35,h-.16,z+s*(d/2+.42));e=(L-.35,h-.16,z+s*(d/2+.42))
  if s>0:quad(e,c,b,a,col)
  else:quad(a,b,c,e,col)
  box(x,h-.31,c[2],w+.76,.18,.16,(59,53,45))
  if tiled:
   count=int(w/.7)
   for j in range(count):
    f=L-.3+(w+.6)*j/count;u=f+(w+.6)/count
    for _ in range(2):
     t=R(.05,.87);t2=min(1.,t+R(.035,.22))
     p=lambda q,g:(q,h+rise+.018-(rise+.16)*g,z+s*(d/2+.42)*g)
     quad(p(f,t),p(f,t2),p(u,t2),p(u,t),tone(col,R(.86,1.14)))
   for j in range(1,10):
    t=j/10
    p=lambda q,g:(q,h+rise+.012-(rise+.16)*g,z+s*(d/2+.42)*g)
    quad(p(L-.31,t),p(L-.31,t+.014),p(U+.31,t+.014),p(U+.31,t),tone(col,.75))
 box(x,h+rise-.02,z,w+.9,.13,.24,tone(col,1.2))
def window(x,y,z,s,shut,door=False):
 h=2.2 if door else 1.22;w=1.35 if door else .92
 box(x,y-.07,z,w+.25,h+.14,.14,(216,204,171))
 box(x,y,z+.082*s,w,h,.12,(67,61,50) if door else (42,49,48))
 if door:
  for f in [-.45,-.18,.18,.45]:box(x+f,y,z+.16*s,.06,h,.045,(88,72,52))
  return
 for f in [-1,1]:box(x+f*.745,y,z+.06*s,.43,h,.14,shut)
 box(x,y+.66,z+.16*s,w,.065,.05,(161,150,119))
 box(x,y,z+.154*s,.056,h,.05,(128,126,109))
 box(x,y-.14,z+.12*s,w+.34,.1,.25,(203,194,163))
def clocktower(x,z):
 col=(189,179,148)
 box(x,0,z,4.3,14.4,4.6,col)
 for y in [7.31,8.19,13.95]:box(x,y,z,4.7,.22,4.96,tone(col,.83))
 for s in [-1,1]:
  for v in [-.68,.68]:
   box(x+v,11.74,z+2.32*s,.64,1.98,.09,(40,45,42))
   box(x+2.16*s,11.74,z+v,.07,1.98,.64,(40,45,42))
  for q in [-1,1]:box(x+q*2.08,0,z+s*2.25,.31,14.32,.36,tone(col,1.11))
 rod((x,14.4,z),(x,19.94,z),3.7,.08,(68,73,78),4)
 rod((x,19.72,z),(x,21.75,z),.065,.051,(42,44,39))
 box(x,21,z,1.05,.105,.115,(42,44,39))
# V0.8 / Aftermath. Keep building footprints, tree roots and gameplay data
# identical to the earlier layout. Art has its own RNG, independent of play.
RUINS={1,3,7,10,14,18,19,23,26}
def rafter(a,b,width,height,col):
 a=np.array(a); b=np.array(b)
 d=b-a; d=d/max(.0001,np.linalg.norm(d))
 l=np.cross(d,np.array([0.,1.,0.]))
 if np.linalg.norm(l)<.01:l=np.array([0.,0.,1.])
 l/=np.linalg.norm(l)
 u=np.cross(l,d)*height*.5;v=l*width*.5
 rims=[[p+u+v,p+u-v,p-u-v,p-u+v] for p in [a,b]]
 for k in range(4):quad(rims[0][k-1],rims[0][k],rims[1][k],rims[1][k-1],tone(col,[.94,1.08,.82,.67][k]))
 quad(*rims[0],tone(col,.74));quad(*reversed(rims[1]),tone(col,.76))

def grit(x,y,z,k):
 a=R(0,pi)
 m=tone(C(['887762','6d5f4b','9e764e','89775e','a59071','c0b292','8f654b','605445','8a5032','b09276']),R(.77,1.11))
 if R(0,1)<.34:
  box(x,y,z,.37*k,.123*k,.201*k,m,a)
 else:tuft(x,y+.057*k,z,R(.072,.245)*k,.116*k,R(.062,.194)*k,m,5,.36)
def damaged(idx,x,z,w,d,h,stone,roof):
 L=x-w/2;U=x+w/2;F=z-d/2;B=z+d/2
 burnt=idx in [1,10,14,19]
 stone=tone(stone,.84 if burnt else .94)
 wood=tone("483224" if burnt else "6b4d32")
 dark=tone("312820")
 brick=tone("884e38")
 foundation=tone("665d51")
 box(x,.008,z,w,.12,d,foundation)
 box(x,.111,z,w-.46,.1,d-.47,tone("453930"))
 # Partition each elevation into courses, leaving real voids for the doors,
 # windows and broken crown. All four faces are open to the courtyard.
 rooms=max(2,round(w/2.63))
 high=h>4.45
 left=idx%2!=1
 strength= -1 if left else 1
 for side in [-1,1]:
  for end in [0,1]:
   length=d if end else w
   n=2 if end else rooms
   div=n*8
   step=length/div
   def loc(p,o=0):
    return (x+side*(w*.5-.158+o),z+p) if end else (x+p,z+side*(d*.5-.158+o))
   def segment(p,sy,sz,width,depth,col,o=0):
    xx,zz=loc(p,o)
    box(xx,sy,zz,depth if end else width,sz,width if end else depth,col)
   cap=[]
   for j in range(div):
    a=(j+.5)/div-.5
    strength0=(1 if end and side==strength else 0 if end else .5+strength*a)
    remainder=.15+.85*min(1.,max(0,(strength0-.24)*2.1))
    if end:
     remainder=.23+.75*(side==strength)+.28*(.45-a)
    if side<0 and not end:remainder=max(.49+R(0,.29),remainder)
    if .45<a:remainder=max(remainder,.58)
    if strength0>.76:remainder=1.
    v=h*remainder+R(-.26,.31)+.115*sin(j*2.7)
    if not end and abs(a)<.16 and side>0:v=min(v,h*.27+R(-.35,.73))
    cap.append(min(h,max(.24,round(v/.2)*.2)))
   for j,crown in enumerate(cap):
    p=-length*.5+(j+.5)*step
    k=j%8
    gap=k in (3,4,5)
    door=(j//8==n//2 and not end)
    a=.07 if door else .89
    b=2.30
    intervals=[(0,a),(b,h-1.95 if high else h+.1),(h-.52,h+.1)] if high else [(0,a),(b,h+.1)]
    if not gap:intervals=[(0,h+.1)]
    for low,hi in intervals:
     hi=min(crown,hi)
     if hi<low+.04:continue
     segment(p,low,hi-low,step+.003,.364,tone(stone,R(.94,1.03)))
     if hi<h-.05 and hi>=crown-.03:
      # Angled caps and loose brickwork.
      segment(p,hi-.04,.08,step,.389,tone(C(["9e8468","8d5c46","735f4a"])))
      for t in range(int(R(0,3))):
       segment(p+R(-.044,.044),hi+.04+.091*t,.098,step*.91,.292,tone(brick,R(.75,1.4)))
     for v in range(2):
      if hi-low<.39:break
      y=R(low+.07,hi-.12)
      if R(0,1)<.18 or hi-y<.55:
       for t in [0,.117]:
        segment(p+t*.21,y+t-.09,.103,step*R(.7,1.),.039,tone(brick,R(.81,1.32)),.181)
    if gap and crown>b and k==4:
     segment(p,b,.132,step*4,.409,tone("695845"))
     if not door:segment(p,a-.106,.113,step*3.47,.472,tone("aa9a7e"))
     for f0 in [-1,1]:
      segment(p+f0*step*1.467,a,b-a,step*.22,.098,tone(wood,1.35),.136)
     if R(0,1)<.61:
      begin=loc(p-step*1.75,.228);end0=loc(p+step*1.72,.23)
      rafter((begin[0],1.12,begin[1]),(end0[0],1.86,end0[1]),.086,.16,tone(wood,1.5))
     if high and crown>h-.4:
      segment(p,h-1.99,.071,step*3.49,.394,tone("b1a181"))
      segment(p,h-.55,.09,step*3.46,.402,wood)
   if end and side==strength:
    for j in range(div):
     p=-length*.5+(j+.5)*step
     height=(1.-abs(p)*2/length)*d*.397
     if height>.019:segment(p,h,height,step,.367,tone(stone,.82))
 # One fragment of roof and an exposed truss, split purlins and loose rafters.
 ridge=h+.415*d
 keep=R(.246,.364)*w
 start=x+strength*(w*.5+.167)
 stop=start-strength*keep
 for sign in [-1,1]:
  def slope(u,t,v=.0):
   return (start-strength*u,ridge-t*(ridge-h+.153)+v,z+sign*(d*.5+.34)*t)
  for j in range(9):
   t=j/9
   b=t+1./9
   length=keep+R(-.32,.19)-(.14 if sign==1 else 0.)
   if j>4 and sign==1:length*=.74
   if j>0 and j<6 and sign==1 and idx%3==0:length*=.41
   quad(slope(0,t),slope(length,t),slope(length,b),slope(0,b),tone(roof,R(.76,.97)))
   rafter(slope(.0,b,.03),slope(length,b,.03),.045,.036,tone(roof,.71))
  for k in range(int(w/1.12)):
   u=.36+k*1.08
   if u>keep+2.6:continue
   t=1.02 if u<keep else R(.41,1.)
   rafter(slope(u,0,-.071),slope(u,t,-.071-max(u-keep-.2,0.)*.63),.135,.19,tone(wood,R(.71,1.08)))
  rafter(slope(.0,.97,-.08),slope(keep+.08,.97,-.08),.177,.154,wood)
 rafter((start,ridge,z),(stop-strength*2.04,ridge-.13,z),.215,.174,dark)
 chimney=x+strength*(w*.5-.85)
 box(chimney,h-1.,z+.2,.785,ridge-h+2.123,.712,tone("784d38"))
 box(chimney,ridge+1.12,z+.2,.89,.137,.802,tone("594c41"))
 for n in range(2):box(chimney+(n-.5)*.4,ridge+1.26,z+.2,.28,.238,.32,brick)
 if high:
  for i in range(5):
   x0=start-strength*(.51+i*.78)
   rafter((x0,h*.52,F),(x0,h*.52-(max(0.,i-2))*.51,B),.153,.183,wood)
  for k in range(7):
   zz=F+.46+k*.27
   rafter((start,h*.53,zz),(start-strength*R(2.,4.15),h*.53,zz),.244,.082,tone(wood,R(.81,1.42)))
 for j in range(9):
  x0=x+R(-w*.39,w*.39)
  z0=z+R(-d*.42,d*.42)
  rafter((x0,.176,z0),(x+R(-w*.47,w*.47),R(.25,2.4),z+R(-d*.41,d*.41)),.136,.174,tone(wood,R(.63,1.15)))
 for i in range(184):
  ang=R(-pi,pi)
  side=R(0.,1.)
  px=x+R(-w*.49,w*.49);pz=z+R(-d*.465,d*.465)
  if i%2: pz=B+R(-1.32,1.67)
  if i%5==1:px=x-strength*w*.5+R(-1.2,1.21)
  k=R(.53,1.56)
  if abs(px-x)>w*.5 or abs(pz-z)>d*.5:k*=.57
  level=.172 if abs(px-x)<w*.5 and abs(pz-z)<d*.5 else .017
  grit(px,level,pz,k)
 for j in range(12):
  px=x+R(-w*.39,w*.39)
  pz=B+R(.27,1.18)
  box(px,.031,pz,R(.28,1.27),R(.03,.12),R(.075,.176),tone(wood,R(.79,1.46)),R(-1.,1.))
def old_clock(x,z):
 # A pair of clock faces with individual gilt hour marks and dark hands.
 for side in [-1,1]:
  zz=z+side*2.355
  yy=9.76
  rod((x,yy,zz),(x,yy,zz+.129*side),1.24,1.24,tone("433932"),24)
  zz+=.133*side
  rod((x,yy,zz),(x,yy,zz+.034*side),1.109,1.102,tone("d3c59e"),24)
  zz+=.081*side
  for i in range(12):
   a=i*pi/6
   rafter((x+.858*cos(a),yy+.858*sin(a),zz),(x+1.03*cos(a),yy+1.03*sin(a),zz),.05,.065,tone("49362d"))
  rafter((x,yy,zz),(x-.334,yy+.58,zz),.11,.095,tone("2f2c28"))
  rafter((x,yy,zz),(x+.82,yy+.25,zz),.105,.056,tone("262722"))
  box(x,yy-.079,zz,.165,.163,.147,tone("594737"))

for idx,(x,z,w,d,h,kind) in enumerate(houses):
 saved=len(faces)
 col=C([(176,155,121),(190,178,151),(174,159,130),(189,170,139),(182,164,128)])
 roof=C([(134,79,53),(96,83,74),(122,76,51),(86,86,81),(143,86,60)])
 if kind==1:col=C([(133,104,75),(147,134,103),(134,117,91)])
 if kind==2:col=(193,185,158);roof=(71,81,91)
 if kind==3:col=(181,133,98)
 shut=C([(74,83,77),(105,73,50),(88,94,77),(76,87,91)])
 box(x,0,z,w,h,d,col)
 box(x,.04,z,w+.14,.48,d+.13,tone(col,.75))
 for t in [-1,1]:
  for s in [-1,1]:box(x+t*(w/2-.14),.2,z+s*(d/2-.08),.44,h-.28,.4,tone(col,1.16))
  for j in range(max(2,round(w/2.7))):
   xx=x-w/2+(j+.5)*w/max(2,round(w/2.7))
   window(xx,.14 if j==1 else 1.09,z+t*d/2,t,shut,j==1)
   if h>4.5:window(xx,h-1.86,z+t*d/2,t,shut)
  box(x+t*w/2,1.1,z,.12,1.36,1.1,(55,60,55))
  if h>4.8:box(x+t*w/2,h-1.84,z,.13,1.2,1.1,(48,56,52))
  for j in range(12):
   xx=x+R(-w*.46,w*.46);y=R(.25,h-.22)
   box(xx,y,z+t*d/2,R(.21,.7),R(.08,.2),.034,tone(col,R(.76,.96)))
 rise=d*(.42 if kind!=2 else .48)
 gable(x,z,w,d,h,rise,roof,col)
 if kind==2:
  clocktower(x+5,z)
  for s in [-1,1]:
   for i in range(4):box(x+i*3-6.7,0,z+s*(d/2+.13),.63,h-.8,.73,tone(col,.95))
 else:
  mx=x+w*.33
  box(mx,h+.1,z+.41,.8,rise+.9,.83,(153,112,88));box(mx,h+rise+1,z+.41,.99,.22,1.0,(95,82,72))
 if kind==3:
  box(x,.04,z+4.4,w+6,.38,2.4,(159,143,119))
  for j in [-5,0,5]:box(x+j,.3,z+5.25,.13,2.6,.14,(82,66,50))
  box(x,2.9,z+4.6,w+1,.18,3.1,(92,88,78))
 if idx in RUINS:
  del faces[saved:];del colors[saved:]
  state=r.getstate();r.seed(947+idx)
  damaged(idx,x,z,w,d,h,col,roof)
  r.setstate(state)
flush('Masonry')
# Railway & telegraph 
for z in [80.8,83.5]:
 for t in [-.74,.74]:box(0,.14,z+t,387,.14,.12,(99,94,85))
 for j in range(-175,176):box(j,.034,z,.25,.12,2.4,C([(99,84,66),(85,75,66)]))
for x,z in [(45,74),(-47,75),(122,75)]:
 for i in [-1.46,1.46]:
  for j in [-1.46,1.46]:box(x+i,0,z+j,.35,6.1,.35,(97,78,59))
 box(x,5.8,z,4.8,.34,4.8,(70,64,54))
 rod((x,6.1,z),(x,9.3,z),2.22,2.22,(119,96,76),14)
 for y in [6.4,7.66,9.2]:rod((x,y,z),(x,y+.16,z),2.28,2.28,(56,58,51),14)
 rod((x,9.33,z),(x,10.6,z),2.62,.06,(79,76,68),14);block(x,z,4,4)
for x in range(-162,163,18):
 for t in [-1,1]:
  z=4+t*.76
  if x<162:
   for j in range(4):
    p=lambda a:(x+a*4.5,6.4-.8*sin(a*pi/4),z)
    rod(p(j),p(j+1),.027,.027,(53,53,46),3)
  box(x,6.15,z,.14,.34,.15,(181,177,142))
 box(x,5.98,4,.17,.19,2.3,(71,56,44));rod((x,0,4),(x,6.66,4),.15,.095,(104,82,60))
for x,z,l,side in walls:
 for i in range(l):
  a=i-l/2+.5
  X=x if side else x+a;Z=z+a if side else z
  h=R(.85,1.21) if i not in (0,l-1) else 1.43
  box(X,0,Z,.57 if side else 1.01,h,1.01 if side else .57,tone('a89979',R(.8,1.04)))
  box(X,h,Z,.68 if side else 1.03,.15,1.03 if side else .68,(163,159,134))
flush('Rail')

def truck(x,z,flip):
 k=flip;paint=C(['616349','676749','4e5441','6c7052']);tire=tone('262522')
 box(x,.59,z,5.55,.46,2.1,tone(paint))
 box(x+.97*k,1.05,z,3.54,.6,2.12,tone(paint,.82))
 box(x+.98*k,1.64,z,3.47,1.04,2.02,tone('85805f'))
 box(x+.98*k,2.67,z,3.31,.15,1.87,tone('98936e'))
 box(x-1.42*k,1.05,z,1.17,1.45,2,tone(paint))
 box(x-1.42*k,2.48,z,1.36,.16,2.15,tone(paint,1.16))
 box(x-2.37*k,1,z,1.05,.68,1.61,tone(paint))
 box(x-2.91*k,1,z,.05,.6,1.12,tone('383b2d'));box(x-2*k,1.81,z,.1,.49,1.74,tone('37454a'))
 for j in [-1,1]:
  box(x-1.42*k,1.82,z+.99*j,.84,.48,.08,tone('33444a'))
  box(x-2.91*k,1.4,z+.81*j,.16,.23,.22,tone('ebd6a1'))
  for i in [2,1,-1.92]:
   rod((x+i*k,.57,z+j*.82),(x+i*k,.57,z+j*1.24),.56,.56,tire,10)
   rod((x+i*k,.57,z+j*1.235),(x+i*k,.57,z+j*1.29),.3,.3,tone(paint),9)
  for i in range(5):box(x+(.03+.61*i)*k,1.64,z+1.014*j,.066,1,.04,tone('625f49'))
 block(x,z,5.7,2.36)
for x,z,k in [(-14,-3,1),(32,6,-1),(15,76,-1),(-32,-61,1),(78,-15,1),(-94,17,1),(116,5,-1),(-116,-6,1)]:truck(x,z,k)
for s in [-1,1]:
 x=121*s
 for j in [-1,1]:
  z=15*j
  for i in range(2):
   X=x+(i-.5)*8
   box(X,0,z,6,2,5,tone('727052'));gable(X,z,6,5,2,1.51,tone('797b5e'),tone('747658'),False)
   box(X,.01,z-2.5*j,1.62,1.9,.05,tone('383934'))
   block(X,z,6,5)
for x,z in [(7,-5),(31,68),(-39,-62),(-23,6),(26,74),(-98,16),(-12,-19),(-120,-8),(123,9),(33,75)]:
 for j in range(6):
  X=x+j%3*1.21;Z=z+.07*(j//3)
  h=.06+j//3*.93
  if j==5:break
  box(X,h,Z,1.16,.9,1.07,tone('927351',R(.88,1.14)))
  for v in [-.36,.36]:box(X+v,h,Z,.1,.96,1.11,tone('544634'))
for x,z in [(-46,51),(-52,57),(-58,45),(66,-62),(76,-72),(74,-61),(93,43),(-82,-57),(-14,50),(88,-31)]:
 rod((x,0,z),(x,2.1,z),1.85,1.61,tone('b49854'),11)
 rod((x,2.1,z),(x,3.6,z),1.91,.31,tone('ceac60'),11)
flush("Convoy")
# Hedges & split rail fences
for a,b,X,Z in hedges:
 l=int(math.hypot(X-a,Z-b));ang=math.atan2(Z-b,X-a)
 for i in range(l):
  x=a+cos(ang)*i;z=b+sin(ang)*i
  if i%4==0:
   box(x,0,z,.16,1.25,.17,tone('706344'))
   for y in [.49,.98]:box(x+cos(ang)*2,y,z+sin(ang)*2,4.1,.11,.08,tone('998267'),ang)
  for _ in range(2):
   tuft(x+R(-.68,.7),.67,z+R(-.64,.71),R(.81,1.34),R(.84,1.48),R(.8,1.4),tone(C(['52602e','5a622e','78813d','64702d','424f2a']),R(.8,1.2)))
flush("Bocage")
for index,(x,z,s) in enumerate(trees):
 near=abs(x)<147 and abs(z)<110
 color=tone(C(['677334','67742e','657333','435428','59662b','5b6b37','817a38','748238','7a8342','596432']),R(.84,1.08))
 h=R(5.2,8)*s;width=R(2,3.2)*s
 trunk=tone(C(['695643','564735','655440','5f5242']))
 rod((x,0,z),(x+.07,h,z),.32*s,.14*s,trunk,6 if near else 4)
 if near:
  for i in range(5):
   a=i*2*pi/5+R(-.5,.5)
   rod((x,h*.37,z),(x+width*.73*sin(a),h*.84,z+width*.73*cos(a)),.135*s,.055*s,trunk,4)
 tuft(x,h,z,width*.98,width*1.15,width,tone(color,.83),7)
 for i in range(33 if near else 6):
  a=i*2.39;u=R(-.7,1.12)
  t=width*math.sqrt(max(.08,1.-u*u))*R(.59,1.06)
  w=width*(R(.28,.58) if near else .8)
  tuft(x+sin(a)*t,h+width*u*1.03,z+cos(a)*t,w,w*R(.92,1.55),w,tone(color,R(.96,1.19)+u*.16),6 if near else 4)
 if near:
  for i in range(4):tuft(x+R(-1.3,1.3),.28,z+R(-1.2,1.2),.89,.63,.89,tone(color,.85),4)
flush("Orchard")
for i in range(8600):
 x,z=R(-143,143),R(-107,107)
 if abs(z)<5 or abs(x-.25*z)<5 or abs(z-82)<4:continue
 c=tone(C(['a3a457','8f914a','777a3e','a8a253','b5a866','998b4d']),R(.84,1.15))
 h=R(.09,.31)
 for j in range(3):
  u=x+R(-.43,.43);v=z+R(-.4,.4)
  tri((u-.105,.015,v),(u+.12,h,v-.12),(u+.16,.015,v+.08),c)
flush("Meadow")
# Loosely scattered meadow plants, exposed branches and fractured paving.
# Batches share materials to stay inexpensive when the formation is large.
rng_state=r.getstate()
r.seed(894140)
terraces=[(-18,-1,1.56),(-12,3,1.39),(7.22,-.8,1.61),(12.48,-6.8,.89),
 (-31.5,-59.,.98),(-26.,-57.41,1.62),(-20.4,-61.1,.94),(-1.,18.,1.16),
 (15.2,70.,.93),(19.8,67.1,1.52),(25.,62.,1.14),(41.,65.,1.21),
 (-39.,6.2,1.19),(-46.,-.89,1.31),(-38.3,1.8,.84),(36.,-1.6,1.47),
 (-15.,-15.67,.88),(-7.,-4.39,1.07),(3.8,7.3,1.42),(3.61,-18.,1.12)]
for x,z,rad in terraces:
 for i in range(37):
  a=R(-pi,pi);d=R(.88,1.45)*rad
  grit(x+sin(a)*d,.016,z+cos(a)*d,R(.27,.93))
 # A shallow uneven rim. The path plane remains level through the center.
 vs=[]
 for i in range(22):
  a=i*pi/11;d=rad*R(.854,1.095)
  vs.append([(x+cos(a)*d*t,y,z+sin(a)*d*t) for t,y in [(.69,.021),(.97,R(.061,.154)),(1.37,.013)]])
 for j,v in enumerate(vs):
  for k in range(2):quad(vs[j-1][k],v[k],v[k+1],vs[j-1][k+1],tone("63513f" if k else "413529",R(.77,1.22)))
for idx,(x,z,w,d,h,kind) in enumerate(houses):
 if idx in RUINS:continue
 if abs(x)>146:continue
 if kind==2:old_clock(x+5,z)
 for side in [-1,1]:
  for corner in [1,-1]:
   # Vertical rainwater pipe and the brackets below the eaves.
   xx=x+corner*(w*.5-.28);zz=z+side*(d*.5+.237)
   rod((xx,.16,zz),(xx,h-.23,zz),.064,.05,tone('565445'),5)
   for v in [.6,h-1.28]:
    box(xx,v,zz,.171,.075,.174,tone('413f35'))
 for j in range(18):
  grit(x+R(-w*.5,w*.5),.008,z+d*.52+R(.06,.98),R(.28,.65))
# Broken handcarts, wheels, split boards, tied parcels, old barrels.
def wheel(x,y,z,rad):
 for j in range(14):
  A=j*2*pi/14;B=A+2*pi/14
  ra=(x+sin(A)*rad,y+cos(A)*rad,z);rb=(x+sin(B)*rad,y+cos(B)*rad,z)
  rafter(ra,rb,.095,.07,tone('4a3523'))
  if j%2==0:rafter(ra,(x,y,z),.039,.044,tone('836548'))
 rod((x,y,z-.107),(x,y,z+.124),.11,.102,tone('4b3b2e'),7)
def barrel(x,z):
 col=tone(C(['81674b','6a553e','967150']))
 for lo,hi,b,t in [(0,.47,.343,.383),(.47,.91,.383,.339)]:
  rod((x,lo,z),(x,hi,z),b,t,col,10)
 for v in [.11,.43,.78]:
  r0=.379 if v!=.43 else .398
  rod((x,v,z),(x,v+.057,z),r0,r0,tone('433b32'),10)
for x,z in [(-7.3,-7.21),(29.54,67.65),(-38.8,-62.14),(13.1,6.98),(26.87,-7.26)]:
 barrel(x,z)
 barrel(x+.84,z+.16)
 wheel(x-1.1,.544,z+.37,.537)
 box(x-.87,.297,z-.15,1.01,.44,.74,tone('86654a'),.195)
 for i in range(7):
  box(x-1.88,.047+.024*i,z+R(-.44,.52),R(.38,1.87),.074,.12,tone('674c34',R(.8,1.18)),R(-.39,.67))
flush('Debris')
for x,z in [(-5.2,-7.9),(22.9,8.4),(-35.6,-53.3),(34.6,66.),(-44.1,1.8),(54.6,-4.4),(-42.65,-35.9),(-26.,-75.2)]:
 h=R(3.21,6.71)
 rod((x,0,z),(x+.18,h,z-.04),.245,.078,tone('443b30'))
 for j in range(7):
  a=R(0,2*pi);y=R(.26,.86)*h;d=R(.45,1.73);b=R(.32,1.33)
  start=(x+.1,y,z)
  q=(x+d*sin(a),y+b*.64,z+d*cos(a))
  p=(q[0]+sin(a)*b*.49,q[1]+.79,q[2]+cos(a)*b*.49)
  rod(start,q,.117,.072,tone('473527'),5)
  rod(q,p,.073,.018,tone('4c4131'),5)
  if j%2:rod(q,(q[0]+.37,q[1]+.48,q[2]-.57),.048,.013,tone('473527'),4)
 for j in range(16):
  grit(x+R(-.81,.81),.01,z+R(-.7,.7),.583)
flush('Timber')
# Seed stalk bundles at the edge of orchard lanes and next to hedgerows.
for i in range(1920):
 if i<720:
  a,b,X0,Z0=C(hedges)
  t=R(.0,1.);delta=C([-1,1])*R(.93,2.1)
  x=a+(X0-a)*t+(delta if X0==a else .0)
  z=b+(Z0-b)*t+(delta if Z0==b else .0)
 elif i<1190:
  x=R(-122.,121.);z=1.6*sin(x*.045)+C([-1,1])*R(4.12,6.)
 elif i<1550:
  x=R(-58.,12.);z=-62.-sin(x*.058)+C([-1,1])*R(2.93,6.)
 else:
  x=R(-88.,90.);z=R(-63.,69.)
  if abs(z)<5.4 or abs(x-.28*z)<4.4:continue
 kind=C(['a29149','838642','787932','8a8038','afa95e','73803e'])
 for k in range(6):
  xx=x+R(-.57,.57);zz=z+R(-.57,.57)
  a=R(.0,2*pi);wx=R(.057,.118)*cos(a);wz=.083*sin(a)
  h=R(.156,.50)
  tri((xx-wx,.012,zz-wz),(xx+.076,h,zz+.03),(xx+wx,.012,zz+wz),tone(kind,R(.76,1.29)))
 if i%7==0:
  color=C(['c1b86d','aa4327','b23321','e6d9bb','d5bc72'])
  for k in range(3):
   xx=x+R(-.34,.34);zz=z+R(-.38,.38);h=R(.25,.57)
   tri((xx-.015,0.,zz),(xx+.053,h,zz),(xx+.015,0.,zz),tone("6d7534"))
   tuft(xx+.053,h,zz,.066,.048,.072,tone(color),4)
flush("Verge")
r.setstate(rng_state)

# Standard glTF binary, directly editable in DCC tools
blob=bytearray()
gl={'asset':{'version':'2.0','generator':'Orchard Forge'},'materials':[{'name':'Paint','doubleSided':True,'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':.91}}],'scenes':[{'nodes':[]}],'scene':0,'nodes':[],'meshes':[],'bufferViews':[],'accessors':[]}
def acc(arr,typ,norm=False):
 i=len(gl['bufferViews']);buf=arr.tobytes()
 gl['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':len(buf),'target':34962})
 blob.extend(buf)
 a={'bufferView':i,'componentType':5121 if norm else 5126,'count':int(len(arr)),'type':typ}
 if norm:a['normalized']=True
 else:a.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
 gl['accessors'].append(a)
 return i
for i,(name,p,co) in enumerate(pieces):
 n=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]);n/=np.maximum(1e-8,np.linalg.norm(n,axis=1)[:,None])
 # Treat little clumps like softly rounded crowns.
 if name in ['Orchard','Meadow','Bocage','Verge']:
  if name=='Meadow':n[:,1]=1.
  else:n[:,1]=np.abs(n[:,1])+.35
  n/=np.maximum(1e-8,np.linalg.norm(n,axis=1)[:,None])
 co=np.c_[np.round((co.astype('f')/255)**2.12*255),np.full(len(co),255)].astype('B')
 attr={'POSITION':acc(p.reshape(-1,3),'VEC3'),'NORMAL':acc(n.repeat(3,0),'VEC3'),'COLOR_0':acc(co.repeat(3,0),'VEC4',True)}
 gl['meshes'].append({'name':name,'primitives':[{'attributes':attr,'material':0}]})
 gl['nodes'].append({'name':name,'mesh':i});gl['scenes'][0]['nodes'].append(i)
 print(name,len(p))
gl['buffers']=[{'byteLength':len(blob)}]
js=json.dumps(gl).encode();js+=b' '*(-len(js)%4)
(out/'bocage.glb').write_bytes(struct.pack('<4s4I',b'glTF',2,28+len(js)+len(blob),len(js),0x4e4f534a)+js+struct.pack('<2I',len(blob),0x004e4942)+blob)
(out/'land.json').write_text(json.dumps({'buildings':solid,'shelter':shelter,'trees':[[x,z,s] for x,z,s in trees if abs(x)<150 and abs(z)<111]}))

# Procedural soil material, ambient occlusion, and roads.
N=3072;W=432.;k=N/W
axis=(np.arange(N,dtype='f')+.5)/k-W/2
X=axis[None,:];Z=axis[:,None]
def noise(n):
 return zoom(rng.normal(size=(n,n)).astype('f'),N/n,order=1)
fine=noise(1170);clump=noise(240);cloud=noise(55);warp=noise(24)
cross=np.abs(X-.292*Z-1.6*np.sin(Z*.09))+clump*.11+fine*.075
main=np.abs(Z-1.6*np.sin(X*.045))+clump*.11+fine*.075
branch=np.minimum(np.abs(Z+62+np.sin(X*.058)),np.abs(Z-62+np.sin(X*.058)))+clump*.15+fine*.116
perp=np.minimum(np.abs(X+95+np.sin(Z*.092)*1.8),np.abs(X-88+np.sin(Z*.085)*1.8))+clump*.1+fine*.08
lines=np.minimum(np.minimum(main*.79,cross*.95),np.minimum(branch*1.1,perp*1.37))
terrain=np.zeros((N,N,3),dtype='f')
def mix(c,f):
 a=np.clip(f,0,1)
 for i in range(3):terrain[:,:,i]+=(c[i]-terrain[:,:,i])*a
rows=np.searchsorted(np.array([-172,-130,-86,-39,0,39,68,82,110,142]),Z+warp*1.8+clump*.48)
cols=np.searchsorted(np.array([-173,-132,-94,-69,-38,-18,25,55,86,116,162]),X+noise(17)*1.99+clump*.41)
patches=(rows*14+cols)
palette=np.array([C([[112,128,64],[160,147,75],[133,133,68],[126,125,68],[153,145,86],[141,144,74],[144,137,77],[124,130,67],[116,126,60],[154,154,88]]) for i in range(240)],dtype='f')
terrain[:]=palette[patches]
a=(patches%4==0)
mix([158,131,84],a*.85)
mix([114,120,64],1-np.maximum(np.abs(X)-29,np.abs(Z)-28)*.21)
shade=np.sin((X+clump*.054+warp*.344)*7.4)*np.where(a,9.3,2.4)+np.cos(Z*2.9)*3
mix([100,112,58],1.-(lines-3)*.65)
mix([154,128,88],(3.1-lines)*1.49)
mix([179,146,101],np.maximum(0,(2.21-lines))*.6)
tracks=np.minimum(np.minimum(abs(main-1.25),abs(cross-1.12)),np.minimum(abs(branch-1),abs(perp-.88)))
mix([100,73,55],.83-tracks*2.76)
mix([94,80,56],.46-np.abs(tracks-.42)*2.65)
mix([161,136,97],(.21-np.abs(tracks-.33))*3.25)
mix([129,119,91],(.59-lines)*.89)
mix([121,115,98],(3.6-abs(Z-82)+fine*.12)*1.38)
ao=Image.new('L',(N,N));dd=ImageDraw.Draw(ao)
def vec(x,z):return (int(N*.5+x*k),int(N*.5+z*k))
def rect(x,z,w,d,v):dd.rectangle((vec(x-w*.5,z-d*.5),vec(x+w*.5,z+d*.5)),v)
for x,z,w,d in solid:
 rect(x,z,w+.45,d+.45,205)
for x,z,w,d in shelter:rect(x,z,w,d,147)
for x,z,s in trees:dd.ellipse([vec(x-s*1.85,z-s*1.85),vec(x+s*1.85,z+s*1.85)],int(R(65,118)))
mask=np.asarray(ao).astype('f')
soil=gaussian_filter(mask,k*1.94)
mix([155,136,97],soil/86)
mix([152,130,94],(15-np.hypot(X,Z))*.15)
detail=cloud*5+warp*5+clump*5.2+fine*6.4+rng.normal(0,7,(N,N)).astype('f')
speckle=noise(534)
detail+=np.clip(1.-np.abs(speckle)*2,0,1)*5
shade=shade*np.clip(lines-.2,0.,1.)+detail
terrain+=shade[:,:,None]
terrain*=np.clip(1.-(.56*gaussian_filter(mask,k*.52)+soil*.58)/242,.31,1.)[:,:,None]
# Rasterize daylight on the soil to preserve direction and contact shadows in low-power mode.
cast=Image.new('L',(N,N)); pen=ImageDraw.Draw(cast)
for name,geometry,_ in pieces:
 if name in ['Meadow','Verge']:continue
 opacity=168 if name=='Orchard' else (178 if name=='Bocage' else 227)
 projected=geometry[:,:,[0,2]]-geometry[:,:,[1]]*np.array([.79,1.02],dtype='f')
 projected=np.int32((projected+W*.5)*k)
 for pts in projected.reshape(-1,6).tolist():pen.polygon(pts,fill=opacity)
shade_sun=gaussian_filter(np.asarray(cast).astype('f')/255,1.32)
for channel,ratio in enumerate([.145,.122,.098]):
 terrain[:,:,channel]*=(1.-ratio*shade_sun)
# Store road, contact shadow, moisture and burned soil separately.
debris=np.zeros_like(lines)
for x,z,rad in terraces:
 i,j=vec(x,z)
 delta=int(k*rad*2.74)
 b=np.s_[j-delta:j+delta,i-delta:i+delta]
 q=(np.hypot(X[:,i-delta:i+delta]-x,Z[j-delta:j+delta,:]-z)+clump[b]*.047+fine[b]*.12)/rad
 debris[b]=np.maximum(debris[b],np.clip(1.-(q-.68)*1.25,0.,1.))
for i,(x,z,w,d,h,kind) in enumerate(houses):
 if i not in RUINS:continue
 xx,zz=vec(x,z)
 dx,dz=int(k*w*.85),int(k*d*1.1)
 b=np.s_[zz-dz:zz+dz,xx-dx:xx+dx]
 q=np.maximum(np.abs(X[:,xx-dx:xx+dx]-x)-w*.46,np.abs(Z[zz-dz:zz+dz,:]-z)-d*.54)
 debris[b]=np.maximum(debris[b],np.clip(.77-.31*q+.08*clump[b]+.09*fine[b],0,1))
road=np.clip((3.45-lines)*1.39,.0,1.)
wet=np.clip(.39-.108*tracks+.198*cloud+.163*clump+.032*fine+.193*road+.11*warp,.015,.98)
wet=np.maximum(wet,debris*.823)
wet*=np.clip(1.-mask*.0047,.0,1.)
fields=np.stack([road,shade_sun,wet,debris],axis=2)
from scipy.ndimage import zoom as resize_field
def half(t):
 return t.reshape((N//2,2,N//2,2,t.shape[-1])).mean(axis=(1,3))
Image.fromarray(np.uint8(half(fields)*255)).save(out/'ground_data.png')
# Neutral fine material for mottled render and leaf highlights
detail_map=np.clip((noise(790)+noise(230)*.8+noise(90)*.44+noise(32)*.36)[:768,:768]*38+128,0.,255.).astype('B')
Image.fromarray(detail_map).save(out/'mottle.png')

mat=Image.fromarray(np.uint8(terrain.clip(0,255)))
mat.save(out/'earth.jpg',quality=93,subsampling=0)
for channel,ratio in enumerate([.36,.315,.203]):
 terrain[:,:,channel]*=(1.-ratio*shade_sun)
mini=Image.fromarray(np.uint8(terrain.clip(0,255))).crop((vec(-144,-108)+vec(144,108))).resize((360,270),Image.Resampling.LANCZOS)
mini.save(out/'atlas.png')

