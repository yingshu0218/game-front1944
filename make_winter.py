"""Original procedural diorama. Run from the build directory (NumPy, SciPy, Pillow)."""
import math,random,struct,json,os
from village import outline, lanes, drives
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
# Compact tree library shared by the entire valley. The projection below
# uses the same scale, yaw, and root as the MultiMesh on the Godot side.
r.seed(78127)
def hardwood(index):
 bark=tone(C(['4b4039','49433d','635749','514a42']))
 H=R(5.5,7.5)
 lean=R(-.66,.52)
 prev=(0,0,0)
 for j in range(1,5):
  tip=(lean*j*.25+R(-.16,.16),H*j*.247,R(-.16,.16))
  rod(prev,tip,.244-.046*(j-1),.238-.046*j,tone(bark,R(.8,1.08)),6)
  prev=tip
 for j in range(10):
  a=j*2.399+R(-.31,.31)
  t=j/10.
  pos=(lean*(.4+.5*t),H*(.39+.554*t),0.)
  span=(1.-.52*t)*R(2.,3.16)
  elbow=(pos[0]+sin(a)*span*.56,pos[1]+R(.39,1.3),cos(a)*span*.56)
  end=(pos[0]+sin(a+.28)*span,elbow[1]+R(.5,1.97),cos(a+.28)*span)
  rod(pos,elbow,.128-.06*t,.069,tone(bark,.85),4)
  rod(elbow,end,.081,.013,bark,3)
  # A line of settled snow on the shoulders of the boughs.
  if j%3!=0:
   p0,p1=np.array(pos),np.array(elbow)
   rod(p0+(0,.112,0),p1+(0,.064,0),.057,.042,tone('d3dbdf'),3)
  for k in range(3):
   a0=a+(-1 if k==1 else 1)*R(.39,1.35)
   radius=R(.44,1.24)
   p=tuple(elbow[d]+(end[d]-elbow[d])*k*.444 for d in range(3))
   q=(p[0]+sin(a0)*radius,p[1]+R(.22,1.64),p[2]+cos(a0)*radius)
   rod(p,q,.047,.009,tone(bark,R(.85,1.12)),3)
   if k==0 or k==2:
    half=tuple(p[d]+(q[d]-p[d])*.57 for d in range(3))
    twig=(half[0]+sin(a0-1.42)*.44,half[1]+R(.48,.981),half[2]+cos(a0-1.42)*.44)
    rod(half,twig,.028,.004,tone(bark,.94),3)
    if R(0,1)<.25:tuft(*twig,.182,.123,.232,tone('796746'),4)
def evergreen(index):
 h=R(7.6,10.43)
 bark=tone('594e42')
 rod((0,0,0),(0,h,0),.238,.034,bark,7)
 green=C(['3a5146','415648','44584e','344a43'])
 width=R(2.16,2.77)
 for j in range(7):
  y=h*(.244+.118*j)
  length=(1.-j/8.)*width
  for i in range(8-j//2):
   a=j*.962+i*(2*pi/(8-j//2))+R(-.135,.135)
   L=length*R(.87,1.12)
   deep=R(.14,.37)*L
   def p(u,v,d):
    return (L*sin(a)*u+v*L*cos(a),y-deep*u+d,L*cos(a)*u-v*L*sin(a))
   col=tone(green,R(.77,1.28))
   peak=p(.11,0.,.847-j*.056)
   lip=p(.795,.0,.198)
   root=p(.018,0.,-.114)
   side=[p(.276,-.265,.23),p(.68,-.302,-.039),p(1.,-.088,-.156),p(.941,.119,-.112),p(.59,.31,-.021),p(.28,.225,.272)]
   snow=tone('d5dfe6',R(.8,1.06))
   for k in range(6):
    tri(side[k-1],root,side[k],tone(col,.71))
    tri(side[k],peak,side[k-1],tone(col,R(.88,1.2)))
   if R(.0,1.)>.16:
    crest=p(.12,.008,.94-j*.056)
    a0=p(.13,-.19,.606-j*.043);b0=p(.43,-.246,.39-j*.021)
    c0=p(.822,.0,.143);d0=p(.467,.217,.43-j*.029);e0=p(.131,.19,.648-j*.052)
    ring=[a0,b0,c0,d0,e0]
    for k in range(5):tri(ring[k],crest,ring[k-1],tone(snow,R(.91,1.035)))
   if j<4:
    for s in [-1,1]:
     tri(p(.38,s*.097,.073),p(.719,.34*s,-.36),p(.608,.079*s,.077),tone(col,.946))
 tuft(0,h*.986,0,.444,.866,.444,tone('c6cfce'),6)
for i in range(8):
 if i<4:hardwood(i)
 else:evergreen(i)
 flush('Bough%02d'%i)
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
(out/'boughs.glb').write_bytes(struct.pack('<4s4I',b'glTF',2,28+len(js)+len(blob),len(js),0x4e4f534a)+js+struct.pack('<2I',len(blob),0x004e4942)+blob)
land=json.loads((out/'land.json').read_text())
trees=land['trees'][:]
# Beyond the playable rectangle are small groups of background trees.
for i in range(83):
 x,z=R(-202,202),R(-161,161)
 if abs(x)<155 and abs(z)<115:continue
 for j in range(3):trees.append([x+R(-5,5),z+R(-5,5),R(.81,1.23)])
roots=[]
for i,(x,z,s) in enumerate(trees):
 variant=r.randrange(4)
 if i>=12 and R(.0,1.)<( .27 if abs(x)<31 and abs(z)<32 else .55):variant+=4
 roots.append([variant,round(x,4),round(z,4),round(s,4),round(R(-pi,pi),4)])
(out/'winter.json').write_text(json.dumps(roots,separators=(',',':')))
# Orthographic projection to match the low December sun. Keep the footprints
# and soft occlusion separate from the shadows for overcast days.
N=2304
W=432.
k=N/W
shadow=Image.new('L',(N,N));pen=ImageDraw.Draw(shadow)
def cast(p,opacity=234):
 projected=p[:,:,[0,2]]-p[:,:,[1]]*np.array([1.028,1.315],dtype='f')
 projected=np.int32((projected+W*.5)*k)
 for pts in projected.reshape(-1,6).tolist():pen.polygon(pts,fill=opacity)
b=(out/'bocage.glb').read_bytes()
length=struct.unpack_from('<I',b,12)[0]
glb=json.loads(b[20:20+length])
for mesh in glb['meshes']:
 name=mesh['name']
 if name in ['Orchard','Meadow','Verge']:continue
 ac=glb['accessors'][mesh['primitives'][0]['attributes']['POSITION']]
 off=glb['bufferViews'][ac['bufferView']]['byteOffset']
 p=np.frombuffer(b,dtype='<f4',count=ac['count']*3,offset=28+length+off).reshape(-1,3,3)
 cast(p,186 if name=='Bocage' else 241)
ao=Image.new('L',(N,N));dd=ImageDraw.Draw(ao)
def vec(x,z):return (int(N*.5+x*k),int(N*.5+z*k))
for i,(x,z,w,d) in enumerate(land['buildings']+land['shelter']):
 angle=land['turns'].get(str(i),0)
 dd.polygon([vec(*p) for p in outline(x,z,w,d,angle)],225)
for v,x,z,s,a in roots:
 p=pieces[v][1].copy()*s
 X,Z=p[:,:,0].copy(),p[:,:,2].copy()
 p[:,:,0]=x+X*cos(a)+Z*sin(a)
 p[:,:,2]=z-X*sin(a)+Z*cos(a)
 cast(p,204 if v<4 else 232)
 dd.ellipse((vec(x-s,z-s),vec(x+s,z+s)),185)
soil=np.asarray(ao).astype('f')/255.
occlusion=gaussian_filter(soil,3.8)*.62+gaussian_filter(soil,9.3)*.51
light=gaussian_filter(np.asarray(shadow).astype('f')/255.,.71)
axis=(np.arange(N,dtype='f')+.5)/k-W/2
X=axis[None,:];Z=axis[:,None]
def noise(n):
 return zoom(rng.normal(size=(n,n)).astype('f'),N/n,order=1)
fine=noise(1090);clump=noise(335);rolling=noise(47)
# Snow compressed in pairs of ruts. The road center stays slightly higher.
wear=np.zeros((N,N),np.float32)
main,cross=lanes(X,Z)
for t,g in [(cross,1.12),(main,1.25),(Z+62+np.sin(X*.058),1.),(Z-62+np.sin(X*.058),1.),(X+95+np.sin(Z*.092)*1.8,.88),(X-88+np.sin(Z*.085)*1.8,.88)]:
 offset=np.abs(t+.121*rolling+.035*clump)
 d=np.abs(offset-g)
 a=.54*np.exp(-d*d*6.7)+.22*np.exp(-np.power((d-.52)*7.,2))+.28*np.exp(-offset*offset*.17)
 wear=np.maximum(wear,a)
drive=drives(X,Z)+.22*rolling+.12*clump
wear=np.maximum(wear,.38*np.exp(-np.power((drive-.74)*3.,2))+.26*np.exp(-drive*drive*.53))
wear=np.maximum(wear,np.clip((3.41-np.abs(Z-82))*.293,0,.53))
wear=np.clip(wear*(1.02+.125*clump+.084*fine+.076*rolling),0,1)
packed=np.clip(np.stack([wear,light,occlusion],axis=2),0,1)
Image.fromarray(np.uint8(packed*255)).save(out/'winter_data.png',optimize=True)
t=np.array([186,198,207])[None,None,:]*(1-.487*wear-.36*light-.44*occlusion+.032*rolling)[:,:,None]
t[:,:,2]-=36*wear
t[:,:,0]+=16*wear
mini=Image.fromarray(np.uint8(t.clip(0,255))).crop((vec(-144,-108)+vec(144,108))).resize((360,270),Image.Resampling.LANCZOS)
mini.save(out/'winter_atlas.png')
print('winter roots',len(roots))
