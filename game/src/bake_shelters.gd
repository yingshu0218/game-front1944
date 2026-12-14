extends SceneTree
## The short scenario uses one mesh for the whole street, with separate
## winter caps. The geometry lives in world coordinates shared with the sim.
const Layout=preload("res://src/street_props.gd")
var base=SurfaceTool.new()
var snow=SurfaceTool.new()
var rng=RandomNumberGenerator.new()
var frost=Color("e5e9ec")
func r(a,b):
	return rng.randf_range(a,b)
func tone(c:Color,t:float):
	return Color(c.r*t,c.g*t,c.b*t)
func _initialize():
	rng.seed=1804
	for st in [base,snow]:st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in Layout.ROWS:
		var mid=Vector3(row[0],0.,row[1])
		var length=row[3]*Layout.PITCH
		match row[2]:
			0:bags(mid,length)
			1:wall(mid,length)
			2:crates(mid,length)
	for st in [base,snow]:
		st.index()
		var mesh=st.commit()
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.vertex_color_is_srgb=true
		mat.roughness=.97
		mesh.surface_set_material(0,mat)
		var filename="res://assets/company/"+("cover" if st==base else "snow_caps")+".res"
		var err=ResourceSaver.save(mesh,filename,ResourceSaver.FLAG_COMPRESS)
		print(filename," vertices ",mesh.surface_get_array_len(0)," bake ",err)
		if err!=OK:quit(1);return
	quit()

func triangle(st,a,b,c,hint,color):
	var n=(b-a).cross(c-a)
	if n.length_squared()<.0000000001:return
	var pts=[a,c,b]
	if n.dot(hint)<0:
		pts=[a,b,c]
		n=-n
	st.set_normal(n.normalized())
	st.set_color(color)
	for p in pts:st.add_vertex(p)
func quad(st,a,b,c,d,hint,col):
	triangle(st,a,b,c,hint,col)
	triangle(st,a,c,d,hint,col)

# Octagonal rims with bevelled upper shoulders, used for both rubble and boards.
func block(st,p,d,col,bevel=.0,rot=Basis.IDENTITY):
	var v=d*.5
	var e=minf(bevel,minf(v.x,v.z)*.5)
	var rim=[Vector3(-v.x+e,0,-v.z),Vector3(v.x-e,0,-v.z),Vector3(v.x,0,-v.z+e),Vector3(v.x,0,v.z-e),Vector3(v.x-e,0,v.z),Vector3(-v.x+e,0,v.z),Vector3(-v.x,0,v.z-e),Vector3(-v.x,0,-v.z+e)]
	var h=Vector3.UP*v.y
	var lip=Vector3.UP*minf(e*.37,v.y*.49)
	var amount=1.-.32*e/minf(v.x,v.z)
	for i in 8:
		if e==0. and i%2==1:continue
		var a=rim[i]
		var b=rim[(i+1)%8]
		var normal=rot*(a+b)
		var c=p+rot*(a+h-lip)
		var f=p+rot*(b+h-lip)
		quad(st,p+rot*(a-h),p+rot*(b-h),f,c,normal,col)
		var g=p+rot*(a*amount+h)
		var j=p+rot*(b*amount+h)
		if e>0.:quad(st,c,f,j,g,normal+rot*h,tone(col,1.034))
		triangle(st,p+rot*h,g,j,rot*h,col)
		triangle(st,p-rot*h,p+rot*(a-h),p+rot*(b-h),rot*(-h),tone(col,.82))

func wall(p,l):
	block(base,p+Vector3.UP*.43,Vector3(.51,.91,l-.09),Color("504b43"))
	for y in 4:
		var start=0.
		while start<l-.01:
			var size=r(.41,.65) if y<3 else r(.56,.78)
			if y%2==1 and start==0.:size=.275
			if l-start-size<.245:size=l-start
			var h=r(.219,.249)
			var pos=p+Vector3(r(-.022,.022),y*.232+.1,start+size*.5-l*.5)
			var rot=Basis(Vector3.UP,r(-.038,.038))
			var c=Color(["8c8576","989383","777264","aaa18e","8a8074","807769"][rng.randi()%6])
			block(base,pos,Vector3(r(.58,.667)+(.072 if y==3 else 0.),h,size-.005),tone(c,.81+y*.06),.039,rot)
			if y==3:
				block(snow,pos+Vector3(r(-.038,.028),.137,0),Vector3(r(.564,.727),r(.047,.094),size+.01),frost,.057,rot)
			start+=size
	for i in 34:
		var p2=p+Vector3((1-2*(i%2))*r(.3,.64),.033,r(-l*.54,l*.54))
		block(base,p2,Vector3(r(.038,.157),r(.067,.162),r(.05,.218)),tone(Color("827968"),r(.69,1.18)),.038,Basis.from_euler(Vector3(r(-.34,.4),r(-1.,1.),r(-.6,.6))))

func crates(p,l):
	var length=l/3.-.042
	var light=Color("987349")
	var iron=Color("474741")
	for k in 3:
		var h=[.88,.831,.911][k]
		var center=p+Vector3(r(-.035,.035),0,(k-1)*l/3.)
		var rot=Basis(Vector3.UP,r(-.025,.025))
		var oak=tone(light,r(.91,1.09))
		block(base,center+Vector3.UP*h*.5,Vector3(.685,h-.018,length-.022),Color("504333"),0.,rot)
		for j in 6:
			var board=tone(oak,r(.83,1.098))
			block(base,center+Vector3.UP*(j+.5)*h/6.,Vector3(.731,h/6.-.006,length),board,.006,rot)
		for side in [-1,1]:
			for end in [-1,1]:
				block(base,center+rot*Vector3(.383*side,h*.5,end*(length*.5-.087)),Vector3(.051,h+.04,.1),oak,.006,rot)
				for row in [.078,h-.077]:
					block(base,center+rot*Vector3(.412*side,row,end*(length*.5-.087)),Vector3(.012,.029,.03),iron,.006,rot)
				block(base,center+rot*Vector3(.0,h*.5+(h*.5-.045)*end,(length*.5+.013)*side),Vector3(.73,.09,.04),oak,.006,rot)
			var rise=h-.154
			var run0=length-.235
			var brace=rot*Basis(Vector3.RIGHT,atan2(rise,run0)*(1-2*(k%2)))
			block(base,center+rot*Vector3(.381*side,h*.5,0),Vector3(.031,.091,sqrt(rise*rise+run0*run0)),tone(oak,1.04),.004,brace)
			block(base,center+rot*Vector3(.0,h+.016,side*(length*.5-.088)),Vector3(.81,.048,.095),oak,.006,rot)
			block(base,center+rot*Vector3(.0,h*.68,side*(length*.5+.015)),Vector3(.29,.061,.041),iron,.007,rot)
		block(snow,center+Vector3.UP*(h+.034),Vector3(.77,.071,length-.032),frost,.05,rot)

func curve(x):
	return signf(x)*pow(absf(x),.61)
func sack(st,p,half0,col,rot,cap=false):
	var rings=[]
	var divisions=12
	var steps=[-1.5708,-.94,-.4,.04,.5,.98,1.5708] if not cap else [-.2,.53,1.17,1.5708]
	for phi in steps:
		var ring=[]
		var height=curve(sin(phi))
		var rad=curve(cos(phi))
		for j in divisions:
			var theta=TAU*j/divisions
			var x=curve(sin(theta))*rad
			var z=curve(cos(theta))*rad
			ring.append(p+rot*(half0*Vector3(x,height*(1.-.148*z*z)+.045*sin(z*5.+x),z)))
		rings.append(ring)
	for k in rings.size()-1:
		var a=rings[k]
		var b=rings[k+1]
		var color=tone(col,[.59,.77,.94,1.,1.02,1.04][k] if not cap else .997)
		for j in divisions:
			var next=(j+1)%divisions
			quad(st,a[j],a[next],b[next],b[j],(a[j]+b[next])*.5-p,color)
func bags(p,l):
	for k in 4:
		var n=roundi(l/.763)
		var width=l/n
		for j in range(-k%2,n):
			var len0=width
			var z=(j+.5)*width-l*.5
			if k%2!=0:
				z+=width*.5
				if j==-1 or j==n-1:
					z+=width*(.25 if j==-1 else -.25)
					len0=width*.5
			if k==3 and (j==-1 or j==n-1):continue
			var center=p+Vector3(r(-.04,.04),.084+.202*k+r(-.008,.008),z)
			var rot=Basis.from_euler(Vector3(r(-.044,.044),r(-.087,.087),r(-.041,.041)))
			var col=tone(Color(["988662","998c6f","938567","938362","a29371"][rng.randi()%5]),r(.86,1.09))
			var half0=Vector3(r(.318,.374)-k*.017,r(.117,.126),len0*.517)
			sack(base,center,half0,col,rot)
			if k==3 or (k==2 and j in [0,n-1]):
				sack(snow,center+rot*Vector3(-.022,.101,.01),half0*Vector3(.91,.594,.957),frost,rot,true)
