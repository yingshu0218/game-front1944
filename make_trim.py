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
houses=[(8, -13, 15, 8.5, 6.6, 2), (-21, -10, 8.5, 6, 6.4, 0), (24, -11, 8, 6, 4.7, 0), (16, -26, 9, 6.4, 5.8, 0), (27, -24, 8, 6, 3.8, 1), (-15, 12, 9, 7, 5.4, 0), (2, 12, 8, 7, 5.9, 0), (24, 16, 6.7, 7, 3.5, 1), (0, 25, 11, 6, 3.7, 1), (-18, 26, 8.4, 5.5, 5, 0), (-11, -73, 8, 6, 4.4, 0), (-41, -58, 5.3, 4, 3.4, 0), (27, 73, 15, 6.5, 5.5, 3), (-85, 48, 10, 6, 4.8, 1), (-73.25453979641611, 55.26483467348094, 8, 5.5, 4.6, 0), (78, -54, 10, 6, 4.8, 1), (101, 58, 10, 6, 4.8, 1), (113.61378418837482, 67.30056987394839, 8, 5.5, 4.6, 0), (-98.67807324317461, -60.58609257507766, 8, 5.5, 4.6, 0), (-130, 88, 10, 6, 4.8, 1), (-117.64010555142276, 98.7837057043173, 8, 5.5, 4.6, 0), (139, -78, 10, 6, 4.8, 1)]
# The existing window recesses lie on the two long faces. Add stone caps,
# blue-grey glazing, lintels, steps, hinges, dormers and rain gutters.
r.seed(5100)
stone=tone('b6aa91');timber=tone('5b4b3b');metal=tone('4b4d48')
for k,(x,z,w,d,h,kind) in enumerate(houses):
 L=x-.5*w
 count=max(2,round(w/2.7))
 rise=d*(.42 if kind!=2 else .48)
 for s in [-1,1]:
  zz=z+s*d*.5
  def front(xx,y,dz,width,height,depth,col):
   box(xx,y,zz+dz*s,width,height,depth,col)
  front(x,h-.41,.242,w+.68,.098,.438,metal)
  front(x,h-.48,.098,w+.33,.138,.17,tone('8a7a65'))
  if h>4.5:front(x,2.77,.061,w+.4,.12,.19,tone(stone,.872))
  for j in range(count):
   xx=L+(j+.5)*w/count
   if j==1:
    front(xx,2.346,.103,1.694,.166,.343,stone)
    front(xx,.004,.39,1.82,.128,.86,tone('706755'))
    front(xx,.122,.195,1.57,.105,.52,stone)
    front(xx+.45,1.14,.186,.095,.154,.079,tone('c6ab77'))
   for y in ([] if j==1 else [1.09])+([h-1.86] if h>4.5 else []):
    front(xx,y+1.238,.146,1.386,.145,.28,tone(stone,1.08))
    front(xx,y+1.21,.153,1.329,.046,.276,tone('544637'))
    color=C(['52636b','394446','424c4d','475155','303b3f'])
    for side in [-1,1]:
     front(xx+side*.226,y+.034,.148,.391,1.126,.013,tone(color,R(.77,1.14)))
     for level in [.209,.99]:
      front(xx+side*.736,y+level,.145,.372,.059,.046,metal)
     front(xx+side*.868,y+.036,.136,.049,1.16,.031,tone('735e49'))
    front(xx,y+.389,.165,.906,.037,.044,tone('a79e86'))
    front(xx,y+.928,.165,.906,.037,.044,tone('a79e86'))
    front(xx,y-.19,.192,1.344,.076,.279,tone('847967'))
  # A few broken runs of pale cut stone on each corner.
  for side in [1,-1]:
   for i in range(1,int((h-.7)/.36)):
    if i%2:front(x+side*(w*.5-.118),i*.36,.129,.47,.328,.085,tone(stone,R(.87,1.13)))
  for j in range(1 if w<9. else 2):
   xx=x-w*.228+j*w*.36
   if kind==2 or (k+j)%4==2:continue
   zz1=z+s*d*.299
   y=h+rise*.451
   roof=tone('4e575d')
   box(xx,y-.28,zz1,1.422,1.217,1.11,tone('857566'))
   box(xx,y-.117,zz1+s*.585,.937,.901,.092,tone('293539'))
   for a in [-1,1]:box(xx+.498*a,y-.122,zz1+s*.65,.091,.93,.079,stone)
   box(xx,y-.12,zz1+s*.65,.06,.881,.051,stone)
   box(xx,y+.325,zz1+s*.65,1.028,.051,.041,stone)
   for a in [-1,1]:
    A=(xx+a*.897,y+.854,zz1+s*.81);B=(xx,y+1.471,zz1+s*.81)
    C0=(xx,y+1.471,zz1-s*.911);D=(xx+a*.897,y+.856,zz1-s*.911)
    quad(A,B,C0,D,roof)
    tri(A,B,(xx,y+.854,zz1+s*.775),timber)
    rod(A,B,.076,.073,metal,5)
    rod(A,D,.072,.062,metal,5)
  # Stone frames on the high, formerly blank gable ends.
  for y in ([1.105,h-1.84] if h>4.8 else [1.105]):
   a=x+s*(w*.5+.132)
   for left in [-1,1]:
    box(a,y-.031,z+left*.606,.168,1.41,.138,stone)
    box(a,y+.023,z+left*.275,.024,1.16,.484,tone('334141'))
   for b in [y-.128,y+.646,y+1.296]:box(a,b,z,.194,.079,1.41,stone)
   box(a,y,z,.135,1.349,.058,tone('aa9a81'))
  if kind==2:
   for a in [-1,1]:
    for v in range(6):
     box(x+5+a*.678,11.86+v*.31,z+2.408*s,.656,.077,.135,tone('695c49'))
     box(x+5+2.247*s,11.86+v*.31,z+a*.678,.135,.077,.656,tone('695c49'))
    rod((x+5+2.14*a,14.,z+2.28*s),(x+5+2.14*a,15.6,z+2.28*s),.16,.025,tone('46413e'),4)
flush("Trim")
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
 co=np.c_[np.round((co.astype('f')/255)**2.12*255),np.full(len(co),255)].astype('B')
 attr={'POSITION':acc(p.reshape(-1,3),'VEC3'),'NORMAL':acc(n.repeat(3,0),'VEC3'),'COLOR_0':acc(co.repeat(3,0),'VEC4',True)}
 gl['meshes'].append({'name':name,'primitives':[{'attributes':attr,'material':0}]})
 gl['nodes'].append({'name':name,'mesh':i});gl['scenes'][0]['nodes'].append(i)
 print(name,len(p))
gl['buffers']=[{'byteLength':len(blob)}]
js=json.dumps(gl).encode();js+=b' '*(-len(js)%4)
(out/'trim.glb').write_bytes(struct.pack('<4s4I',b'glTF',2,28+len(js)+len(blob),len(js),0x4e4f534a)+js+struct.pack('<2I',len(blob),0x004e4942)+blob)
