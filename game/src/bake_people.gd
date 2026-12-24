extends SceneTree
## Original parametric characters. Bake once after changing a pattern.
## godot --headless --path game --script res://src/bake_people.gd
## Append -- --uniforms to rebuild only the twelve bodies.
## UV carries the joint and side. UV2 carries the material category.
var st:SurfaceTool
var channel:int
var near_view:bool
var kind:int
var side_id:int
var material:int=0
var jacket:Color
var pant:Color
var canvas:Color
var steel:Color
var harness:Color
var belt:Color
var flesh=Color("bc8469")
var hide=Color("513829")
var brass=Color("a19166")
var coal=Color("302a24")
var ivory=Color("e1d8be")
var green=Color("387055")

func _initialize():
	for lod in 2:
		near_view=lod==1
		for team in 2:
			if "--duo" in OS.get_cmdline_user_args() or "--props" in OS.get_cmdline_user_args():continue
			side_id=team
			for role in 3:
				kind=role
				channel=16 if kind==2 else 0
				# Washed olive cotton and russet wool against cooler field grey.
				jacket=Color("a59868" if team==0 else "647878")
				pant=Color("716041" if team==0 else "505958")
				canvas=Color("b8ad7b" if team==0 else "837859")
				steel=Color("646737" if team==0 else "414e50")
				belt=Color("71683e" if team==0 else "312a24")
				harness=canvas if team==0 else Color("332e27")
				brass=Color("a19166" if team==0 else "777b72")
				st=SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				uniform()
				if near_view:tailoring()
				face()
				helmet()
				pack()
				for s in [-1,1]:
					trousers(s)
					sleeves(s)
				equipment()
				st.index()
				var mesh=st.commit()
				var file="res://assets/company/field_%d.res"%(lod*6+team*3+kind)
				if ResourceSaver.save(mesh,file,ResourceSaver.FLAG_COMPRESS)!=OK:
					quit(2)
					return
				print(file,"  vertices ",mesh.surface_get_array_len(0)," faces ",mesh.surface_get_array_index_len(0)/3)
		if "--uniforms" in OS.get_cmdline_user_args():continue
		channel=0
		for i in 8:
			if "--duo" in OS.get_cmdline_user_args() and i not in [3,5]:continue
			st=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			costume(i)
			st.index()
			var asset=st.commit()
			if near_view:card_image(asset,i)
			# Only the in-world silhouettes carry a brief animated light.
			st.deindex()
			light_accent(asset.get_aabb().end.x)
			moving_parts(i)
			st.index()
			asset=st.commit()
			var name="res://assets/company/prop_%d.res"%(lod*8+i)
			if ResourceSaver.save(asset,name,ResourceSaver.FLAG_COMPRESS)!=OK:
				quit(2)
				return
			print(name,"  vertices ",asset.surface_get_array_len(0))
	quit()

func light_accent(x:float):
	# A folded star shares joint 7. UV2.y retains the model-space anchor.
	st.set_uv(Vector2(7.,0.))
	st.set_uv2(Vector2(24.,x))
	var start=Vector3(x,.036,0.)
	var rim=[]
	var n=12 if near_view else 6
	for j in n:
		var theta=TAU*j/n
		var point=Vector3(.126 if j%2==0 else .071,cos(theta)*.094,sin(theta)*.094)
		if j%2:
			point.y*=.44
			point.z*=.44
		else:
			point.x+=.053*sin(theta*2.+.55)
			point.y*=.89+.3*cos(theta*3.)
		rim.append(start+point)
	for j in n:
		for v in [start,rim[j],rim[(j+1)%n],start+Vector3(.318,.014,.006),rim[(j+1)%n],rim[j]]:
			vertex(v,Vector3.UP,Color("fff3b8") if v==start else (Color("ff872d") if v.x>x+.2 else Color("ffb446")))

func tint(col:Color,k:float)->Color:
	return Color(col.r*k,col.g*k,col.b*k)

func vertex(p:Vector3,n:Vector3,c:Color):
	st.set_normal(n)
	st.set_color(c)
	st.add_vertex(p)

func label(part:int,s:int,mat:int):
	st.set_uv(Vector2(channel+part,s))
	# Only the M1 shell may carry a net. Keep the medic's marking legible.
	st.set_uv2(Vector2(mat,1. if part==6 and mat==3 and side_id==0 and kind!=2 else .0))

# Cross sections (height, half depth, half width, local offset, shade).
# The exponent interpolates between an ellipse and a rounded rectangle.
func shell(base:Vector3,rows:Array,c:Color,part=0,s=0,mat=0,count=10,power=1.,basis=Basis.IDENTITY,wrinkle=0.,skirt=false):
	label(part,s,mat)
	var loops=[]
	var norm=[]
	var colors=[]
	if not near_view:count=mini(6,count)
	for row in rows:
		var positions=PackedVector3Array()
		var normals=PackedVector3Array()
		var tones=PackedColorArray()
		var layer=loops.size()
		var lo=rows[maxi(layer-1,0)]
		var hi=rows[mini(layer+1,rows.size()-1)]
		var slope=1./maxf(.0001,hi[0]-lo[0])
		for i in count:
			var u=TAU*float(i)/count
			var x=cos(u)
			var z=sin(u)
			var dx=signf(x)*pow(absf(x),power)
			var dz=signf(z)*pow(absf(z),power)
			var ripple=wrinkle*(.49*sin(u*3.0+row[0]*12.)+.32*sin(u*6.0+row[0]*31.)+.19*cos(u*5.0-row[0]*32.))
			var px=(row[1]+ripple)*dx+row[3]
			var pz=(row[2]+ripple)*dz
			var n=Vector3(signf(x)*pow(absf(x),2.-power)/row[1],0.,signf(z)*pow(absf(z),2.-power)/row[2]).normalized()
			n.y=-(n.x*((hi[1]-lo[1])*dx+hi[3]-lo[3])+n.z*(hi[2]-lo[2])*dz)*slope
			if wrinkle>0:
				n.y+=.087*sin(7.*u+row[0]*21.)
			var y=row[0]+ripple*.45
			if skirt:
				# Pressed helmet skirt: clear the brow, drop over ears and nape.
				var drop=1.-smoothstep(.20,.75,x)
				y-=(.052*drop+.02*maxf(-x,.0))*(1.-smoothstep(1.71,1.796,y))
			positions.append(base+basis*Vector3(px,y,pz))
			normals.append((basis*n).normalized())
			tones.append(tint(c,row[4]*clampf(1.+ripple*8.,.83,1.15)))
		loops.append(positions)
		norm.append(normals)
		colors.append(tones)
	for k in range(1,loops.size()):
		for i in count:
			var j=(i+1)%count
			for item in [Vector2i(k-1,i),Vector2i(k-1,j),Vector2i(k,i),Vector2i(k,i),Vector2i(k-1,j),Vector2i(k,j)]:
				vertex(loops[item.x][item.y],norm[item.x][item.y],colors[item.x][item.y])
	for k in [0,loops.size()-1]:
		var up=basis.y*(1. if k else -1.)
		var tone=tint(c,rows[k][4]*(1. if k else .71))
		for i in range(1,count-1):
			for j in [0,i,i+1] if k else [0,i+1,i]:
				vertex(loops[k][j],up,tone)

func oval(p:Vector3,rad:Vector3,c:Color,part=0,s=0,mat=0,count=8,basis=Basis.IDENTITY):
	var l=[]
	for v in [-1.22,-.61,0.,.61,1.22] if near_view else [-.98,.03,.98]:
		l.append([sin(v)*rad.y,cos(v)*rad.x,cos(v)*rad.z,0.,.96+.06*sin(v)])
	shell(p,l,c,part,s,mat,count,1.,basis)

func slab(p:Vector3,size:Vector3,c:Color,part=0,s=0,mat=0,ori=Basis.IDENTITY):
	label(part,s,mat)
	var h=size*.5
	for face in 6:
		var axis=face%3
		var sense=1. if face<3 else -1.
		var n=Vector3.ZERO
		n[axis]=sense
		var cc=tint(c,.94 if axis!=1 else (1.03 if sense>0. else .71))
		for pair in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(1,-1)]:
			var q=n
			q[(axis+1)%3]=pair.x*sense
			q[(axis+2)%3]=pair.y
			vertex(p+ori*(q*h),ori*n,cc)

func strap(a:Vector3,b:Vector3,w:float,depth:float,col:Color,part=0,s=0,mat=0,axis=Vector3.BACK):
	var y=(b-a).normalized()
	var x=y.cross(axis).normalized()
	slab((a+b)*.5,Vector3(depth,a.distance_to(b)+.006,w),col,part,s,mat,Basis(x,y,x.cross(y)))

func pouch(p:Vector3,size:Vector3,c:Color,part=0,s=0,rot=Basis.IDENTITY,front=1.):
	if near_view:
		var h=size.y*.5
		shell(p,[[-h,size.x*.35,size.z*.43,0.,.71],[-h*.82,size.x*.5,size.z*.5,0.,.86],[.6*h,size.x*.5,size.z*.5,0.,1.],[h,size.x*.42,size.z*.48,0.,.98]],c,part,s,2,10,.46,rot)
		slab(p+rot*Vector3(size.x*.46*front,.217*size.y,0.),Vector3(.026,size.y*.36,size.z*1.01),tint(c,1.06),part,s,2,rot)
		slab(p+rot*Vector3((size.x*.46+.016)*front,.115*size.y,0.),Vector3(.009,.035,.021),belt,part,s,2,rot)
		slab(p+rot*Vector3((size.x*.46+.022)*front,.10*size.y,0.),Vector3(.005,.010,.011),brass,part,s,3,rot)
	else:slab(p,size,c,part,s,2,rot)

func uniform():
	var rows=[[.795,.155,.191,0.,.84],[.93,.164,.19,0.,.88],[1.10,.167,.195,.0,1.],[1.33,.16,.215,.0,1.02],[1.448,.135,.232,-.014,1.],[1.51,.1,.135,-.004,1.03]]
	if near_view:
		rows=[[.782,.135,.167,-.019,.69],[.807,.165,.20,-.009,.85],[.862,.16,.202,-.003,.98],[.921,.168,.192,.0,.87],[.991,.149,.182,-.006,.69],[1.042,.163,.189,.0,.98],[1.072,.177,.196,.008,.94],[1.098,.159,.186,.004,.81],[1.123,.163,.192,-.003,1.],[1.158,.156,.186,0.,.93],[1.246,.155,.198,.0,1.],[1.336,.164,.216,.0,1.],[1.42,.156,.23,-.01,.99],[1.478,.126,.217,-.012,1.02],[1.508,.094,.141,-.004,.94]]
	if side_id==0:
		# Short, bloused field jacket closed below the web belt.
		for row in rows:
			if row[0]<.95:row[0]=.95-(.95-row[0])*.56
		shell(Vector3.ZERO,[[.78,.149,.171,0.,.77],[.901,.166,.197,0.,.85]],pant,0,0,2,10)
	else:
		# Longer tunic skirt, visible below the ammunition pouches.
		for row in rows:
			if row[0]<.95:row[0]=.95-(.95-row[0])*1.34
	shell(Vector3.ZERO,rows,jacket,0,0,2,16,.91,Basis.IDENTITY,.008)
	shell(Vector3.ZERO,[[.961,.167,.20,-.003,.82],[1.031,.163,.199,-.003,1.]],belt,0,0,2,16,.82)
	slab(Vector3(.171,.995,0.),Vector3(.027,.059,.084),brass,0,0,3)
	var blue=Color("414a41") if side_id==1 else Color("534e36")
	shell(Vector3.ZERO,[[1.443,.120,.116,0.,.7],[1.53,.115,.121,0.,.95],[1.527,.099,.10,.01,1.]],blue,0,0,2,12)
	shell(Vector3.ZERO,[[1.478,.092,.09,0.,.67],[1.63,.085,.081,.017,1.]],flesh,0,0,1,10)
	for s in [-1,1]:
		var rot=Basis(Vector3.UP,-s*.44)
		if kind!=2:
			# Separate web pockets and three-cell dark leather boxes.
			var cells=2 if side_id==0 else 3
			var width=.086 if side_id==0 else .058
			for i in cells:
				var pos=Vector3(.153,.977,.117*s)+rot*Vector3(.0,.0,(i-(cells-1)*.5)*width*s)
				pouch(pos,Vector3(.096,.132,width-.004),tint(harness,.8 if side_id==0 else 1.12),0,0,rot)
		else:pouch(Vector3(.154,.948,.127*s),Vector3(.087,.149,.151),canvas,0,0,rot)
		if side_id==1:
			pouch(Vector3(.138,.83,.115*s),Vector3(.045,.151,.139),tint(jacket,.92),0,0,rot)
			pouch(Vector3(.148,1.288,.085*s),Vector3(.047,.132,.107),tint(jacket,1.06))
		elif near_view:
			strap(Vector3(.155,1.03,.095*s),Vector3(.097,1.125,.167*s),.024,.018,tint(jacket,.79),0,0,2,Vector3.UP)
		if not near_view:
			strap(Vector3(.155,1.022,.117*s),Vector3(.147,1.406,.156*s),.049,.030,harness,0,0,12)
			strap(Vector3(.147,1.406,.156*s),Vector3(.017,1.501,.158*s),.049,.030,harness,0,0,12)
			strap(Vector3(-.171,1.326,.149*s),Vector3(.017,1.501,.158*s),.049,.030,harness,0,0,12)
		if near_view:
			slab(Vector3(.175,1.303,.146*s),Vector3(.018,.023,.056),tint(canvas,.84),0,0,12)
			strap(Vector3(.107,1.482,.143*s),Vector3(-.06,1.479,.174*s),.051,.023,tint(jacket,.92),0,0,2,Vector3.UP)
			slab(Vector3(.167,1.37,.157*s),Vector3(.028,.075,.061),belt,0,0,2)
			slab(Vector3(.179,1.376,.158*s),Vector3(.013,.035,.066),brass,0,0,3)
			slab(Vector3(.184,1.376,.158*s),Vector3(.01,.021,.042),canvas,0,0,2)
			slab(Vector3(.175,1.22,.137*s),Vector3(.02,.136,.045),tint(harness,.93),0,0,12)
	if near_view:
		slab(Vector3(.163,1.242,0.),Vector3(.02,.38,.032),tint(jacket,.92),0,0,2)
		for y in [1.124,1.203,1.285,1.365]:
			oval(Vector3(.175,y,.0),Vector3(.007,.009,.009),belt,0,0,3,6)
		slab(Vector3(.186,.996,0.),Vector3(.013,.043,.057),belt,0,0,2)

func piping(a:Vector3,b:Vector3,side:Vector3,w:float,c:Color,limb=0,index=0,fabric=12):
	var v=b-a
	var across=side.normalized()
	var n=v.normalized().cross(across).normalized()
	var y=across.cross(n).normalized()
	slab((a+b)*.5,Vector3(.0036,v.length()+.001,w),c,limb,index,fabric,Basis(n,y,across))

func tailoring():
	# Scarf folds at the base of the neck, and a doubled, open lapel.
	var wool=Color("716745") if side_id==0 else Color("495552")
	var seam=tint(jacket,.59)
	var dark=tint(harness,.57)
	var trim=tint(canvas,1.08)
	shell(Vector3.ZERO,[[1.443,.115,.111,.013,.7],[1.468,.131,.126,.016,.91],[1.474,.121,.121,.017,.66],[1.485,.132,.122,.019,1.],[1.50,.116,.114,.022,.86],[1.513,.121,.118,.023,1.],[1.526,.114,.116,.013,.72],[1.535,.118,.113,.017,.95],[1.542,.1,.098,.012,.82]],wool,0,0,2,24,1.,Basis.IDENTITY,.004)
	for s in [-1,1]:
		var outside=Vector3(.128,1.398,.141*s)
		var point=Vector3(.19,1.365,.044*s)
		var tip=Vector3(.131,1.506,.081*s)
		var back=Vector3(.044,1.498,.159*s)
		var join=Vector3(.155,1.445,.113*s)
		label(0,0,2)
		for edge in [[point,outside,join],[point,join,tip],[tip,join,back],[back,join,outside]]:
			for p in edge:
				var light=1.09 if p==tip or p==join else .83
				vertex(p,Vector3(.81,.51,s*.34).normalized(),tint(jacket,light))
		piping(point,tip,Vector3.BACK,.004,tint(jacket,.73),0,0,2)
		piping(point,outside,Vector3.UP,.004,tint(jacket,.74),0,0,2)
		# Webbing follows shoulder contour. Wraps over the yoke into the pack.
		var path=[Vector3(-.174,1.328,.141*s),Vector3(-.105,1.452,.15*s),Vector3(-.055,1.502,.158*s),Vector3(.013,1.514,.158*s),Vector3(.095,1.472,.161*s),Vector3(.150,1.414,.16*s),Vector3(.169,1.367,.157*s),Vector3(.175,1.298,.146*s),Vector3(.168,1.079,.121*s),Vector3(.164,1.022,.117*s)]
		for i in range(1,len(path)):
			var head=path[i-1]
			var tail=path[i]
			strap(head,tail,.051,.021,harness,0,0,12)
			var n=(tail-head).cross(Vector3.BACK).normalized()*-.0115
			for side in [-.019,.019]:
				var offset=n+Vector3.BACK*side
				piping(head+offset,tail+offset,Vector3.BACK,.003,dark,0,0,12)
		var f=Vector3(.187,1.378,.158*s)
		for h in [-.022,.022]:
			slab(f+Vector3(.002,h,0.),Vector3(.008,.006,.064),tint(brass,.85),0,0,3)
		for w in [-.031,.031]:
			slab(f+Vector3(.002,0.,w),Vector3(.008,.046,.006),tint(brass,.79),0,0,3)
		for i in 4:
			oval(Vector3(.19,1.264-.038*i,.14*s),Vector3(.003,.005,.005),dark,0,0,6,6)
		var mid=Vector3(.195,1.312,.085*s)
		for x in [-1.,1.]:
			piping(mid+Vector3(0.,-.021,.0),mid+Vector3(0.,0.,x*.047),Vector3.UP,.005,seam,0,0,2)
		oval(mid+Vector3(.002,-.008,.0),Vector3(.006,.007,.007),tint(belt,.95),0,0,6,7)
		# Stitching at the boot toe and a layered, ribbed leather heel.
		var boot=Color("46352b") if side_id==0 else Color("302e2c")
		var axis=Vector3.BACK
		var b=Vector3(0.,0.,s*.111)
		for i in 6:
			var dy=sin(float(i)*PI/5.)
			piping(b+Vector3(.092+.018*dy,.105,i*.019-.057),b+Vector3(.092+.018*sin((i+1)*PI/6.),.105,(i+1)*.019-.057),Vector3.RIGHT,.004,tint(boot,1.53),1,s,6)
		for i in 5:
			slab(b+Vector3(.061+i*.026,.008,0.),Vector3(.015,.014,.134-i*.006),tint(coal,.69),1,s,6)
		for h in ([.161,.322] if side_id==0 else [.175,.239]):
			slab(b+Vector3(-.018,h+.011,.083*s),Vector3(.026,.013,.006),belt,2,s,6)
			slab(b+Vector3(.012,h+.011,.082*s),Vector3(.056,.016,.007),tint(belt,1.12),2,s,6)
		# Very shallow stitched pleats lie on top of the rucksack flap.
		if kind!=2 and side_id==0:
			var backplate=Vector3(-.336,1.186,.0)
			for i in [-1,1]:
				slab(backplate+Vector3(-.003,0.,s*.073+i*.024),Vector3(.007,.161,.006),dark,0,0,12)
			for h in [1.207,1.232]:
				slab(Vector3(-.366,h,.121*s),Vector3(.01,.006,.056),brass,0,0,3)
			slab(Vector3(-.363,1.219,.121*s),Vector3(.011,.019,.036),belt,0,0,6)
			slab(Vector3(-.365,1.321,.122*s),Vector3(.017,.044,.043),dark,0,0,12)
			var roll_end=Vector3(-.253,1.412,.244*s)
			# The spiral is on the exposed end, under the two retaining straps.
			for i in 32:
				var r=.011+i*.00165
				var a=i*.46
				var c=Vector3(cos(a),sin(a),0.)
				var d=Vector3(cos(a+.46),sin(a+.46),0.)
				piping(roll_end+c*r,roll_end+d*(r+.00165),c,.0045,tint(canvas,.57),0,0,2)
			oval(roll_end-Vector3(0.,0.,.005*s),Vector3(.068,.068,.005),tint(canvas,.83),0,0,2,16)
	# Recessed buckle and two loops for the waist belt.
	for side in [-1,1]:
		slab(Vector3(.194,.998,.039*side),Vector3(.009,.058,.007),brass,0,0,3)
		slab(Vector3(.196,.998+.025*side,0.),Vector3(.009,.009,.08),brass,0,0,3)

func trousers(s):
	var z=s*.111
	var center=Vector3(0.,0.,z)
	var upper=[[.437,.086,.084,.013,.82],[.70,.117,.103,.0,1.],[.935,.122,.11,.0,.8]]
	var lower=[[.145,.073,.068,0.,.75],[.329,.087,.078,.0,.95],[.438,.087,.079,.0,.91],[.521,.091,.086,.0,.97]]
	if near_view:
		upper=[[.435,.078,.074,.011,.76],[.478,.096,.088,.012,.82],[.518,.109,.089,.009,.98],[.554,.096,.089,.003,.78],[.586,.104,.095,.006,.93],[.687,.112,.103,.002,1.],[.782,.127,.11,.002,.96],[.843,.132,.112,.0,.88],[.95,.105,.094,.0,.68]]
		lower=[[.139,.072,.062,.0,.68],[.28,.083,.073,-.006,.93],[.345,.087,.076,.0,.78],[.374,.104,.086,.0,.94],[.399,.095,.08,.0,.75],[.431,.106,.086,.0,1.],[.474,.096,.089,.0,.88],[.518,.093,.081,.0,.95]]
	shell(center,upper,pant,3,s,2,10,.96,Basis.IDENTITY,.007)
	shell(center,lower,pant,2,s,2,10,.98,Basis.IDENTITY,.005)
	var gaiter=Color("a38f5f") if side_id==0 else Color("655d45")
	var cuff=.348 if side_id==0 else .267
	shell(center,[[.108,.085,.071,0.,.7],[.19,.079,.065,0.,.87],[cuff,.092,.078,-.01,1.]],gaiter,2,s,12,9)
	if near_view:
		for h in ([.161,.322] if side_id==0 else [.175,.239]):
			shell(center,[[h,.091,.078,-.006,.9],[h+.022,.093,.08,-.006,1.]],tint(gaiter,.76) if side_id==0 else belt,2,s,6,9)
			slab(Vector3(-.015,h+.011,z+.079*s),Vector3(.035,.022,.005),brass,2,s,3)
		# Canvas leggings, metal eyelets, crossed laces and folded side seams.
		for h in ([.193,.216,.239,.262,.285] if side_id==0 else []):
			for d in [-1,1]:
				oval(Vector3(.078,h,z+d*.030),Vector3(.005,.007,.007),tint(brass,.73),2,s,3,5)
				strap(Vector3(.086,h,z+d*.03),Vector3(.084,h+.022,z-d*.03),.005,.006,tint(hide,1.31),2,s,6,Vector3.UP)
		strap(Vector3(.0,.588,s*.207),Vector3(.0,.813,s*.227),.006,.006,tint(pant,.68),3,s,2)
		strap(Vector3(.0,.586,s*.206),Vector3(.0,.52,s*.201),.005,.006,tint(pant,1.11),3,s,2)
		oval(Vector3(.087,.49,z),Vector3(.023,.049,.067),tint(pant,.91),3,s,2,10)
	var boot=Color("46352b") if side_id==0 else Color("302e2c")
	shell(center,[[.005,.148,.073,.056,.62],[.031,.15,.076,.056,.93],[.042,.151,.078,.056,1.12]],coal,1,s,6,12,.69)
	shell(center,[[.038,.146,.075,.056,.73],[.087,.147,.072,.056,.98],[.102,.132,.068,.046,1.02],[.136,.09,.069,.004,.96],[.181,.079,.072,.0,.9]],boot,1,s,6,12,.79)
	if near_view:
		shell(center,[[.029,.151,.076,.056,.94],[.037,.152,.078,.056,1.]],tint(boot,1.34),1,s,6,14,.68)
		for edge in [-1,1]:
			strap(Vector3(.124,.093,z+.064*edge),Vector3(.059,.127,z+.065*edge),.007,.007,tint(boot,.78),1,s,6)
		strap(Vector3(.081,.109,z-.062),Vector3(.081,.109,z+.062),.01,.012,tint(boot,1.23),1,s,6,Vector3.UP)
		slab(Vector3(.029,.157,z),Vector3(.135,.021,.134),tint(boot,.94),1,s,6)
		slab(Vector3(-.032,.024,z),Vector3(.121,.048,.138),coal,1,s,6)

func sleeves(s):
	var a=Vector3(0.,0.,s*.227)
	var top=[[1.103,.072,.073,.0,.85],[1.325,.091,.084,0.,.98],[1.433,.093,.088,0.,1.],[1.504,.04,.044,.0,1.06]]
	var fore=[[.866,.07,.06,0.,.84],[1.064,.079,.073,0.,1.],[1.196,.08,.076,0.,.88]]
	if near_view:
		top=[[1.092,.057,.065,.0,.81],[1.143,.085,.081,.0,.89],[1.188,.084,.078,-.006,.98],[1.212,.079,.076,0.,.8],[1.257,.092,.081,.003,1.],[1.311,.088,.08,0.,.94],[1.398,.108,.096,0.,1.],[1.445,.1,.081,0.,1.02],[1.49,.066,.059,.0,1.04],[1.507,.035,.031,.0,1.]]
		fore=[[.865,.072,.061,.0,.76],[.92,.075,.066,0.,.98],[.96,.07,.062,.0,.8],[.989,.081,.066,0.,1.],[1.051,.077,.072,0.,.96],[1.095,.087,.079,.0,1.],[1.141,.089,.075,0.,.9],[1.193,.067,.067,0.,.78]]
	shell(a,top,jacket,4,s,2,10,1.,Basis.IDENTITY,.004)
	shell(a,fore,jacket,5,s,2,10,1.,Basis.IDENTITY,.005)
	shell(a,[[.867,.074,.066,0.,.77],[.918,.076,.067,.0,.93]],jacket,5,s,2,9)
	if kind==2:
		shell(a,[[1.30,.101,.094,0.,.91],[1.405,.112,.101,0.,1.]],ivory,4,s,0,10)
		slab(Vector3(.0,1.353,s*.334),Vector3(.079,.022,.012),green,4,s)
		slab(Vector3(.0,1.353,s*.335),Vector3(.024,.078,.012),green,4,s)
	elif side_id==0 and s<0:
		# Woven shoulder patch replaces the coloured identification band.
		oval(Vector3(.0,1.387,s*.322),Vector3(.045,.055,.009),Color("384838"),4,s,12,8)
		if near_view:
			for dir in [-1,1]:
				strap(Vector3(dir*.026,1.382,s*.332),Vector3(0.,1.405,s*.332),.009,.008,canvas,4,s,12,Vector3.UP)
	elif side_id==1 and near_view:
		var board=Vector3(.012,1.49,.195*s)
		slab(board,Vector3(.064,.017,.106),Color("3c4945"),0,0,2)
		for edge in [-1,1]:
			slab(board+Vector3(edge*.029,.01,0.),Vector3(.005,.006,.105),Color("afa886"),0,0,12)
		for n in [0,1]:
			strap(Vector3(.156,1.436+n*.012,.065*s),Vector3(.123,1.461+n*.012,.125*s),.005,.006,Color("c4c0a3"),0,0,12,Vector3.UP)
	if near_view:
		shell(a,[[.878,.075,.067,0.,.78],[.885,.076,.068,0.,1.02]],tint(jacket,.97),5,s,2,11)
		slab(Vector3(.0,.899,s*.30),Vector3(.036,.024,.009),tint(jacket,.85),5,s,2)
		oval(Vector3(.0,.899,s*.307),Vector3(.008,.008,.004),belt,5,s,6,6)
		# Stitched reinforcement and a long seam on the outside of the sleeve.
		oval(Vector3(-.069,1.166,s*.239),Vector3(.023,.077,.061),tint(jacket,.89),4,s,2,10)
		strap(Vector3(.000,1.273,s*.314),Vector3(.000,1.417,s*.322),.006,.006,tint(jacket,.73),4,s,2)
	var hand=tint(flesh,.9)
	if not near_view:
		oval(a+Vector3(.008,.829,0.),Vector3(.056,.076,.045),hand,5,s,1)
		return
	# Wrist, palm, then independent tapered fingers. Their rest pose is open.
	shell(a,[[.785,.041,.018,.006,.84],[.799,.052,.025,.005,1.],[.828,.051,.030,.004,.96],[.855,.04,.031,.003,.98],[.888,.036,.03,0.,.86]],hand,5,s,1,11,.81)
	oval(a+Vector3(.037,.829,-.02*s),Vector3(.022,.032,.018),tint(hand,1.04),5,s,1,8)
	oval(a+Vector3(.05,.81,-.044*s),Vector3(.014,.029,.015),tint(hand,1.07),5,s,17,8,Basis(Vector3.RIGHT,s*.74))
	for i in 4:
		var len=[.066,.084,.093,.083][i]
		var r=[.0109,.0124,.0128,.0121][i]
		var base=a+Vector3(-.031+.024*i,.803,.002*s)
		var rot=Basis(Vector3.BACK,(i-1.6)*.071)
		var finger=[[-len,r*.7,r*.65,0.,.82],[-len+.006,r*.88,r*.97,.0,1.],[-len*.73,r*.83,r*.91,.0,.94],[-len*.64,r*.93,r*.97,.0,1.],[-len*.44,r*.88,r*.97,.0,.86],[-len*.37,r*.96,r*1.03,.0,1.03],[-len*.16,r,.016,.0,.97],[.004,r*1.05,.019,.0,.89]]
		shell(base,finger,tint(hand,.97+.015*i),5,s,16,8,.95,rot)
		oval(base+rot*Vector3(0.,-len+.014,.008*s),Vector3(.0076,.0092,.003),tint(hand,1.11),5,s,16,7,rot)

func face():
	var skin=flesh
	var rows=[[1.531,.069,.056,.06,.75],[1.571,.109,.092,.03,1.],[1.664,.12,.099,.022,1.],[1.759,.12,.10,.01,.88],[1.807,.069,.08,.008,.78]]
	if near_view:sculpted_face()
	else:shell(Vector3.ZERO,rows,skin,6,0,1,12,.91)
	shell(Vector3.ZERO,[[1.577,.028,.052,-.066,.71],[1.606,.047,.085,-.05,.82],[1.663,.066,.102,-.042,.97],[1.74,.073,.105,-.043,.84]],Color("493329"),6,0,7,22)
	if not near_view:
		shell(Vector3.ZERO,[[1.618,.017,.024,.143,.69],[1.63,.022,.021,.151,1.07],[1.676,.012,.014,.135,.99],[1.684,.008,.011,.127,.93]],skin,6,0,1,8)

# Skull sections run from the chin to the crown. For the close model the
# entire cheek, orbit, nose, mouth and jaw are sculpted on one continuous mesh.
# [height mm relative to 1.5, facial plane, radius across, back of head].
const PROFILE=[
[23.,116.,27.,59.],[28.,132.,43.,27.],[35.,139.,55.,1.],
[44.,141.,64.,-19.],[51.,140.,70.,-35.],[59.,137.,76.,-46.],
[67.,134.,81.,-55.],[78.,136.,85.,-69.],[87.,137.,87.,-77.],
[96.,137.,89.,-83.],[111.,134.,94.,-89.],[121.,132.,97.,-92.],
[132.,130.,99.,-96.],[145.,129.,101.,-99.],[159.,127.,102.,-101.],
[169.,129.,102.,-104.],[180.,135.,102.,-106.],[190.,136.,103.,-109.],
[204.,135.,104.,-110.],[220.,132.,104.,-111.],[242.,128.,103.,-109.],
[267.,116.,97.,-102.],[287.,87.,77.,-82.],[302.,15.,12.,-21.]]
func profile(h:float)->Vector3:
	for j in range(1,PROFILE.size()):
		var b=PROFILE[j]
		if h<=b[0]:
			var a=PROFILE[j-1]
			var m=clampf((h-a[0])/(b[0]-a[0]),0.,1.)
			return Vector3(lerpf(a[1],b[1],m),lerpf(a[2],b[2],m),lerpf(a[3],b[3],m))
	return Vector3(15.,12.,-21.)
func spot(z:float,h:float,sz:float,sh:float)->float:
	return exp(-z*z/(sz*sz)-h*h/(sh*sh))
func features(z:float,h:float)->float:
	var a=absf(z)
	# Cheekbones, hollow below, orbit, brow ridge, inner socket.
	var sculpt=9.*spot(a-58.,h-132.,29.,17.)-5.*spot(a-64.,h-94.,21.,27.)
	sculpt-=2.2*spot(a-32.+.39*(h-93.),h-99.,4.7,17.)
	sculpt+=1.35*spot(a-20.,h-84.,8.,12.)
	sculpt-=7.8*spot(a-39.,h-159.,25.,11.)
	sculpt+=5.5*spot(a-37.,h-177.,28.,8.)-2.6*spot(a-20.,h-162.,8.,12.)
	sculpt+=2.6*spot(a-43.,h-149.,17.,4.)
	# Nasal bridge, wings, tip, philtrum.
	sculpt+=18.*spot(a,h-146.,10.8,31.)+8.7*spot(a,h-134.,10.2,17.)
	sculpt+=14.8*spot(a,h-128.,11.,9.2)+12.9*spot(a-14.,h-121.,8.2,7.3)
	sculpt-=2.2*spot(a-22.,h-115.,3.,7.)
	sculpt+=1.8*spot(a-4.,h-105.,3.,10.)-1.6*spot(a,h-105.,3.,12.)
	var v=h+5.*pow(a/30.,2.)
	sculpt+=6.3*spot(a,v-92.,23.,5.)+7.4*spot(a,v-80.,21.,5.)
	sculpt+=3.8*spot(a,h-45.,29.,9.)-1.9*spot(a,h-67.,24.,5.)
	sculpt-=2.25*spot(a-29.,h-85.,6.,6.)
	return sculpt
func face_color(z:float,h:float)->Color:
	var a=absf(z)
	var blush=spot(a-62.,h-129.,30.,18.)+.83*spot(a,h-124.,20.,14.)
	var ao=.365*spot(a-38.,h-162.,26.,11.)+.15*spot(a-42.,h-149.,24.,6.)
	ao+=.16*spot(a,h-114.,22.,5.)+.11*spot(a-26.,h-92.,7.,16.)
	ao+=.12*spot(a-36.,h-178.,30.,7.)+.095*spot(a-60.,h-97.,21.,17.)
	ao+=.18*smoothstep(164.,213.,h)+.095*(1.-smoothstep(27.,53.,h))
	ao+=.081*spot(a-31.+.34*(h-91.),h-98.,3.7,16.)+.084*spot(a-28.,h-80.,6.,7.)
	ao+=.065*spot(a-42.,h-143.+.115*(a-35.),22.,1.9)
	var mouth=absf(h-86.+4.*(a*a)/900.)
	var vermilion=(1.-smoothstep(4.,10.,mouth))*(1.-smoothstep(15.,31.,a))*.71
	var tone=flesh.lerp(Color("bc614f"),.47*blush).lerp(Color("a3584c"),vermilion)
	return tint(tone,1.-ao)

func plane_at(z:float,h:float,pr:Vector3)->float:
	var c=sqrt(maxf(0.,1.-z*z/(pr.y*pr.y)))
	return (pr.x+pr.z)*.5+(pr.x-pr.z)*.5*pow(c,.74)+features(z,h)*smoothstep(.0,.52,c)
func feature_point(z:float,h:float,offset:float)->Vector3:
	return Vector3(.001*(plane_at(z,h,profile(h))+offset),1.5+.001*h,.001*z)

func sculpted_face():
	var rows=[]
	var normals=[]
	var colors=[]
	var levels=[23,28,33,38,43,48,54,60,65,70,74,78,81,84,86,88,91,94,97,101,106,111,114,117,120,123,126,129,132,136,140,144,147,150,153,155,158,161,164,166,169,172,175,178,182,187,193,201,214,228,242,267,287,302]
	# More samples through the center, with only twelve segments around the nape.
	var front=74
	var total=front+12
	for h in levels:
		var pp=profile(h)
		var loop=PackedVector3Array()
		var tone=PackedColorArray()
		for q in total:
			var a=PI*(float(q)/front-.5) if q<=front else PI*(.5+float(q-front)/12.)
			var z=pp.y*sin(a)
			var x=(pp.x+pp.z)*.5+(pp.x-pp.z)*.5*cos(a)
			if q<=front:x=plane_at(z,h,pp)
			loop.append(Vector3(x*.001,h*.001+1.5,z*.001))
			tone.append(face_color(z,h) if q<=front else tint(flesh,.82))
		rows.append(loop)
		colors.append(tone)
	label(6,0,1)
	for k in rows.size():
		var nrm=PackedVector3Array()
		for i in total:
			var horizontal=rows[k][(i+1)%total]-rows[k][posmod(i-1,total)]
			var vertical=rows[mini(k+1,rows.size()-1)][i]-rows[maxi(0,k-1)][i]
			nrm.append(vertical.cross(horizontal).normalized())
		normals.append(nrm)
	for k in range(1,rows.size()):
		for i in total:
			var j=(i+1)%total
			for r in [Vector2i(k-1,i),Vector2i(k-1,j),Vector2i(k,i),Vector2i(k,i),Vector2i(k-1,j),Vector2i(k,j)]:
				vertex(rows[r.x][r.y],normals[r.x][r.y],colors[r.x][r.y])
	for s in [-1,1]:
		var rot=Basis(Vector3.UP,-s*.44)
		oval(Vector3(.001,1.628,.102*s),Vector3(.021,.039,.017),tint(flesh,.93),6,0,1,10)
		oval(Vector3(.008,1.628,.115*s),Vector3(.012,.024,.006),tint(flesh,.62),6,0,1,8)
		oval(feature_point(s*12.,118.,.75),Vector3(.0023,.0021,.0044),Color("633825"),6,0,1,8,rot)
		# Draw eyelid margins and eyebrows as arched ribbons conforming to the face.
		for layer in [4,14,8,15,18,19]:
			var edges=[]
			for i in 17:
				var a=float(i)/16.
				var u=a*2.-1.
				var shape=pow(maxf(.0,1.-u*u),.7)
				var z=(39.+u*18.6)*s
				var y=159.+u*1.94
				var top=5.58*shape
				var bottom=-4.1*shape
				var raise=4.+1.7*shape
				var color=Color("ad9980")
				if layer==18:
					y+=8.7*shape+.62
					top=.11
					bottom=-1.38*shape
					raise=1.62
					color=Color("89543d")
				if layer==19:
					y-=4.*shape
					top=.67*shape
					bottom=-1.32*shape
					raise=5.1
					color=Color("995e4a")
				if layer==14:
					y+=top+.3
					top=1.62*shape
					bottom=-.5*shape
					raise+=.22
					color=Color("452a21")
				if layer==8:
					z=(40.+u*27.)*s
					y=174.+5.9*shape+2.7*u-1.9*u*u+.89*sin(u*6.)
					top=(3.9-1.3*u)*shape
					bottom=(-3.5+1.42*u)*shape
					raise=1.05
					color=Color("493124")
				if layer==15:
					y-=6.4*shape
					top=.85*shape
					bottom=-.65*shape
					raise=1.68
					color=Color("86533f")
				var l=feature_point(z,y+bottom,raise)
				var r=feature_point(z,y+top,raise)
				if layer==4 or layer==14:
					var f=feature_point(z,y- (0. if layer==4 else 5.9*shape+.3),raise)
					l.x=f.x
					r.x=f.x
				edges.append([l,r])
				if i>0:
					label(6,0,layer)
					var normal=rot*Vector3.RIGHT
					for q in [edges[i-1][0],l,r,edges[i-1][0],r,edges[i-1][1]]:vertex(q,normal,color)
		var iris=feature_point(s*39.,159.,6.32)
		oval(iris,Vector3(.002,.0053,.0065),Color("43372b"),6,0,11,12,rot)
		oval(iris+Vector3(.0018,0.,s*.0006),Vector3(.0015,.0032,.0038),Color("231e1a"),6,0,11,9,rot)
		oval(iris+Vector3(.003,.002,-.001+s*.001),Vector3(.0011,.0013,.0013),ivory,6,0,11,6)
		oval(Vector3(-.002,1.676,s*.101),Vector3(.025,.034,.011),Color("44342a"),6,0,7,9)
		for i in 8:
			var h=1.677+sin(2.4*i)*.005
			var x=.015-.012*i
			var z=s*(.103-.0028*i)
			oval(Vector3(x,h,z),Vector3(.009,.021+.015*(i/8.),.006),tint(Color("493329"),.72+.29*cos(i)),6,0,7,6,Basis(Vector3.BACK,-.24-.056*i))
	var last=[]
	for i in 25:
		var t=float(i)/12.-1.
		var y=86.-2.5*t*t+1.3*sin(absf(t)*PI*2.)
		var top=feature_point(t*30.,y+1.16*(1.-t*t),2.1)
		var bottom=feature_point(t*30.,y-1.44*(1.-t*t),2.1)
		if i>0:
			label(6,0,10)
			for q in [last[0],top,bottom,last[0],bottom,last[1]]:vertex(q,Vector3.RIGHT,Color("55291e"))
		last=[top,bottom]

func helmet():
	var col=ivory.darkened(.07) if kind==2 else steel
	var brim=Color("403d2e") if side_id==0 else Color("313838")
	var rows=[[1.709,.157,.146,.0,.85],[1.743,.158,.145,.0,.91],[1.828,.133,.122,-.001,1.],[1.867,.092,.086,-.005,1.05],[1.883,.029,.03,-.009,1.07]]
	if side_id==1:
		rows=[[1.704,.18,.153,-.014,.86],[1.729,.166,.147,-.008,.94],[1.742,.155,.14,-.003,.92],[1.815,.143,.123,-.004,1.],[1.864,.095,.086,-.003,1.06],[1.878,.03,.03,-.002,1.07]]
	if near_view:
		var low=rows[0]
		var middle=rows[1 if side_id==0 else 2]
		var c=-.005 if side_id==0 else -.008
		var radii=Vector3(.157,.146,.14) if side_id==0 else Vector3(.156,.141,.136)
		rows=[low,middle]
		for i in range(1,11):
			var turn=float(i)*PI/20.
			var ring=maxf(.041,cos(turn))
			rows.append([middle[0]+sin(turn)*radii.z,radii.x*ring,radii.y*ring,c,.92+.13*sin(turn)])
	var skirt=side_id==1
	shell(Vector3.ZERO,rows,col,6,0,3,34,1.,Basis.IDENTITY,.0,skirt)
	var brim_size=.182 if side_id==0 else .195
	var brim_x=.012 if side_id==0 else -.012
	shell(Vector3.ZERO,[[1.695,brim_size,.157,brim_x,.82],[1.705,brim_size+.002,.157,brim_x,1.]],brim,6,0,3,38,1.,Basis.IDENTITY,.0,skirt)
	shell(Vector3.ZERO,[[1.705,brim_size+.002,.158,brim_x,.91],[1.717,.161,.147,.0,1.]],col,6,0,3,38,1.,Basis.IDENTITY,.0,skirt)
	if side_id==0:
		shell(Vector3.ZERO,[[1.723,.16,.149,.0,.81],[1.749,.16,.147,.0,1.]],tint(canvas,.81),6,0,12,32)
	if kind==2:
		slab(Vector3(-.006,1.886,0.),Vector3(.119,.008,.035),green,6)
		slab(Vector3(-.006,1.887,0.),Vector3(.034,.009,.12),green,6)
		slab(Vector3(.159,1.769,0.),Vector3(.012,.029,.091),green,6)
		slab(Vector3(.157,1.769,0.),Vector3(.014,.098,.031),green,6,0,0,Basis(Vector3.BACK,.2))
	if not near_view:return
	shell(Vector3.ZERO,[[1.695,brim_size+.002,.1575,brim_x,.82],[1.698,brim_size+.002,.1575,brim_x,.91]],tint(steel,.86),6,0,3,36,1.,Basis.IDENTITY,.0,skirt)
	for s in [-1,1]:
		# Thin rim, chin-strap adjusters and the retaining loops.
		var y=1.682 if side_id==0 else 1.665
		strap(Vector3(.072,1.689,s*.138),Vector3(.029,y,s*.132),.012,.013,tint(belt,1.14),6,0,6)
		oval(Vector3(.051,1.619,s*.114),Vector3(.006,.006,.0035),tint(brass,.67),6,0,3,7)
		if side_id==0:
			for u in [-.73,.19,.88,2.1]:
				var pos=Vector3(cos(u)*.159,1.735,s*sin(u)*.149)
				slab(pos,Vector3(.009,.033,.014),tint(canvas,.92),6,0,12,Basis(Vector3.UP,-s*u))
			slab(Vector3(.071,1.736,s*.131),Vector3(.011,.041,.016),tint(canvas,.86),6,0,12,Basis(Vector3.UP,s*.55))
		strap(Vector3(.036,y+.021,s*.126),Vector3(.062,1.569,s*.086),.015,.014,belt,6,0,6)
		strap(Vector3(.062,1.569,s*.086),Vector3(.094,1.524,s*.036),.013,.018,belt,6,0,6)
		slab(Vector3(.052,1.621,s*.109),Vector3(.021,.017,.011),brass,6,0,3,Basis(Vector3.BACK,.28))
		oval(Vector3(.013,1.759,.147*s),Vector3(.011,.01,.009),brim,6,0,3,7)
		slab(Vector3(-.044,1.738,s*.141),Vector3(.044,.023,.009),tint(col,.73),6,0,3)
	slab(Vector3(.095,1.525,0.),Vector3(.019,.014,.081),belt,6,0,6)

# Lightweight marching kit. The Y straps meet above a diagonal, ribbed
# filter canister. The bread bag hangs separately from the belt.
func field_gear():
	var ring=Vector3(-.183,1.294,.0)
	for s in [-1,1]:
		strap(Vector3(-.166,1.363,.144*s),ring,.042,.026,harness,0,0,6)
	strap(ring,Vector3(-.179,1.002,.0),.044,.022,harness,0,0,6)
	oval(ring,Vector3(.018,.031,.029),brass,0,0,3)
	pouch(Vector3(-.185,.905,.093),Vector3(.126,.242,.226),tint(canvas,.89),0,0,Basis(Vector3.UP,.23),-1.)
	var axis=Basis(Vector3.RIGHT,1.06)
	var c=Vector3(-.249,1.163,-.028)
	var enamel=Color("515944")
	shell(c,[[-.189,.068,.068,0.,.75],[-.177,.079,.079,0.,1.],[.148,.079,.079,0.,.92],[.152,.087,.087,0.,.78],[.193,.087,.087,0.,1.]],enamel,0,0,3,12,1.,axis)
	for h in [-.159,.146]:
		shell(c+axis.y*h,[[-.01,.087,.087,0.,.76],[.01,.087,.087,0.,1.]],harness,0,0,6,12,1.,axis)
	if near_view:
		for i in range(-5,6):
			var rib=axis*Vector3(-cos(i*.264),.0,sin(i*.264))
			strap(c+rib*.08-axis.y*.137,c+rib*.08+axis.y*.12,.008,.009,tint(enamel,1.2),0,0,3,rib)
		slab(c+axis.y*.17+Vector3(-.088,0.,0.),Vector3(.011,.046,.026),brass,0,0,3,axis)
		strap(Vector3(-.086,1.478,.168),c+axis.y*.14,.021,.022,tint(canvas,.68),0,0,12)
	var canteen=Vector3(-.176,.933,-.153)
	oval(canteen,Vector3(.082,.116,.067),Color("68533b"),0,0,6)
	strap(canteen+Vector3(-.082,-.094,0.),canteen+Vector3(-.082,.086,0.),.024,.013,belt,0,0,6)
	shell(canteen,[[.052,.083,.061,0.,.85],[.115,.063,.05,0.,1.]],steel,0,0,3,9)

func pack():
	if side_id==1 and kind!=2:
		field_gear()
		return
	var cover=tint(canvas,.72) if kind!=2 else ivory
	var dy=.34 if kind!=1 else .432
	pouch(Vector3(-.239,1.203,.0),Vector3(.169,dy,.352),cover,0,0,Basis.IDENTITY,-1.)
	if kind==2:
		slab(Vector3(-.357,1.186,.0),Vector3(.028,.073,.237),green)
		slab(Vector3(-.358,1.186,.0),Vector3(.027,.233,.068),green)
	else:
		var rot=Basis(Vector3.RIGHT,PI*.5)
		shell(Vector3(-.253,1.412,.0),[[-.233,.061,.061,.0,.76],[-.209,.083,.086,.0,.96],[.0,.08,.08,.0,1.],[.209,.083,.086,.0,1.],[.233,.061,.061,.0,.79]],canvas,0,0,2,10,1.,rot)
		if near_view:
			for s in [-1,1]:
				shell(Vector3(-.253,1.412,.128*s),[[-.017,.087,.089,.0,.85],[.017,.087,.089,.0,1.]],belt,0,0,6,9,1.,rot)
				oval(Vector3(-.253,1.412,.235*s),Vector3(.043,.043,.005),tint(canvas,.7),0,0,2,8)
				oval(Vector3(-.253,1.412,.239*s),Vector3(.022,.022,.005),tint(canvas,.9),0,0,2,8)
				slab(Vector3(-.342,1.2,.121*s),Vector3(.019,.37,.036),belt,0,0,6)
				slab(Vector3(-.357,1.22,.121*s),Vector3(.009,.025,.048),brass,0,0,3)
	if near_view:
		pouch(Vector3(-.19,.952,-.153),Vector3(.111,.177,.175),canvas.darkened(.16),0,0,Basis(Vector3.UP,-.53),-1.)
		var p=Vector3(-.177,.946,.184)
		shell(p,[[-.105,.05,.05,.0,.83],[-.081,.087,.064,.0,1.],[.049,.088,.064,.0,1.],[.086,.053,.041,.0,.84]],tint(steel,1.17),0,0,2,10)
		slab(p+Vector3(-.02,.0,.059),Vector3(.043,.186,.018),belt,0,0,6)
		shell(p,[[.073,.033,.031,.0,.88],[.121,.031,.031,.0,1.]],coal,0,0,3,7)

func kit(p:Vector3,size:Vector3,tone:String,part:int,s=0,pitch=0.):
	slab(p,size,Color(tone),part,s,6,Basis(Vector3.FORWARD,pitch))

func equipment():
	# Stylised props in joint-local coordinates. The hand targets and the
	# carried object share the same transform when a character changes pose.
	if kind!=2:
		kit(Vector3(.000,.0,0),Vector3(.053,.954,.053),"a67b46",8)
		kit(Vector3(.000,-.49,0),Vector3(.075,.243,.211),"515750",8,0,.05)
		kit(Vector3(-.019,-.59,0),Vector3(.064,.066,.155),"797969",8)
		kit(Vector3(.0,.44,0),Vector3(.064,.064,.209),"694833",8)
	# Open, marked field bag, visible only during first aid.
	kit(Vector3(.0,.098,0),Vector3(.34,.189,.231),"b4aa84",9)
	kit(Vector3(.0,.201,0),Vector3(.35,.051,.234),"f1edd3",9)
	kit(Vector3(.0,.232,0),Vector3(.185,.021,.051),"256047",9)
	kit(Vector3(.0,.233,0),Vector3(.05,.022,.171),"256047",9)

# Eight stylised prop silhouettes, authored as coloured contours. Local
# XY is the illustration plane. All variants share joint #7 of the actor.
const EDGE=Color("34383a")
const INK=Color("212728")
const SHINE=Color("6b7371")
const PALE=Color("b49a65")
const CLOTH=Color("867654")

func silhouette(rows,col,material_id=21,squareness=.46):
	var outline=[]
	for r in rows:
		outline.append([r[0],(r[1]-r[2])*.5,r[3],(r[1]+r[2])*.5,r[4] if r.size()>4 else 1.])
	shell(Vector3.ZERO,outline,col,7,0,material_id,10,squareness,Basis(Vector3.UP,Vector3.RIGHT,Vector3.FORWARD))

func accent_shape(p,span,col,mat=22,angle=.0):
	slab(p,span,col,7,0,mat,Basis(Vector3.BACK,angle))

# Per-vertex tags keep the moving parts in the same instanced draw.
# Both levels keep the main silhouettes. Only the near rig needs links.
const MAG=26
const CLIP=27
const LID=28
const LINK=29
const HANDLE=30
const CHARGER=31
const SLING=32

func moving_parts(i):
	# Centres match handle_socket(). Add only to the live meshes, after
	# computing the muzzle and the roster thumbnail.
	if i in [2,3,4,5,6,7]:
		var knob=[Vector3(.185,.047,.084),Vector3(.125,.028,-.088),Vector3(.182,.04,-.098),Vector3(.287,.019,.117),Vector3(.189,.031,.092),Vector3(.256,.04,.114)][i-2]
		var rail=knob
		rail.z*=.57
		accent_shape(rail,Vector3(.018,.021,absf(knob.z)*.88),EDGE,CHARGER)
		accent_shape(knob,Vector3(.039,.036,.03),INK,CHARGER)
		if near_view:
			accent_shape(knob+Vector3(.0,.013,.0),Vector3(.036,.009,.032),SHINE,CHARGER)
	if i in [0,1] and near_view:
		accent_shape(Vector3(.145,.107,0),Vector3(.042,.083,.045),INK,CLIP)
		for k in 5:
			accent_shape(Vector3(.16,.073+.018*k,0),Vector3(.079,.014,.047),Color("c49c50"),CLIP)
	elif i in [5,7]:
		accent_shape(Vector3(.185,.116,0),Vector3(.292,.022,.111),EDGE,LID)
		if near_view:
			accent_shape(Vector3(.061,.134,0),Vector3(.042,.02,.075),INK,LID)
			for k in 7:
				accent_shape(Vector3(.19,.109,-.035*k),Vector3(.109,.022,.029),Color("b49a5d"),LINK)
				accent_shape(Vector3(.183,.11,-.035*k),Vector3(.036,.024,.033),EDGE,LINK)

func costume(i):
	var cedar=[Color("94522e"),Color("5d3927"),Color("b98348"),Color("58402d"),Color("805533"),Color("67442e"),Color("a66637"),Color("644730")][i]
	var dark=tint(cedar,.67)
	var lacquer=tint(cedar,1.18)
	var end=[.952,1.064,.758,.611,1.023,1.155,.688,1.116][i]
	var heel=[-.32,-.34,-.258,-.253,-.32,-.336,-.277,-.31][i]
	var length=[.797,.832,.504,.387,.677,.857,.39,.932][i]
	var width=[.043,.028,.037,.047,.059,.057,.044,.059][i]
	var tip=[.021,.016,.019,.026,.029,.036,.025,.042][i]
	if i==6:
		silhouette([[heel,-.014,-.156,.031],[heel+.028,.003,-.147,.042],[-.151,.031,-.084,.038],[-.08,.035,-.036,.033],[-.032,.04,-.026,.028],[.009,.025,-.03,.024]],cedar)
		accent_shape(Vector3(heel,-.084,0),Vector3(.021,.141,.082),INK)
		silhouette([[-.069,.072,-.015,.043],[.228,.078,-.048,.046],[.284,.065,-.031,.04],[.391,.056,.006,.034]],INK,22,.22)
		silhouette([[.196,.021,-.031,.032],[.23,.019,-.059,.043],[.398,.015,-.029,.037],[.433,.021,-.013,.028]],lacquer)
		accent_shape(Vector3(.001,-.07,0),Vector3(.068,.149,.061),dark,21,-.37)
		accent_shape(Vector3(.12,-.131,0),Vector3(.088,.226,.07),EDGE,MAG,-.15)
		accent_shape(Vector3(.104,-.241,0),Vector3(.1,.022,.076),INK,MAG,-.15)
		if near_view:
			accent_shape(Vector3(.101,.059,0),Vector3(.286,.014,.096),SHINE)
			for k in 6:accent_shape(Vector3(.445+.019*k,.036,0),Vector3(.013,.065,.064),INK)
	elif i==7:
		silhouette([[heel,.024,-.12,.037],[heel+.062,.025,-.11,.041],[-.102,.045,-.039,.032],[.065,.047,-.044,.032]],cedar)
		silhouette([[-.033,.099,-.064,.048],[.068,.111,-.085,.062],[.39,.104,-.077,.063],[.449,.067,-.026,.051]],Color("373e3b"),22,.24)
		silhouette([[.413,.083,-.021,.053],[.438,.088,-.023,.056],[.945,.08,-.013,.048],[1.078,.075,-.006,.043]],Color("565a53"),22,.91)
		accent_shape(Vector3(.053,-.102,0),Vector3(.068,.143,.078),dark,21,-.226)
		accent_shape(Vector3(.171,-.117,.066),Vector3(.235,.213,.154),Color("887a4c"),23)
		accent_shape(Vector3(.171,-.058,.067),Vector3(.248,.039,.169),Color("514633"),23)
		if near_view:
			for side in [-1,1]:
				for k in 10:
					accent_shape(Vector3(.486+.055*k,.049,.052*side),Vector3(.036,.024,.016),INK)
					accent_shape(Vector3(.501+.055*k,.012,.05*side),Vector3(.026,.019,.016),INK)
				accent_shape(Vector3(.19,.084,.063*side),Vector3(.36,.019,.009),SHINE)
			accent_shape(Vector3(.64,.051,.0),Vector3(.029,.121,.121),EDGE)
			accent_shape(Vector3(1.05,.044,0),Vector3(.069,.089,.092),INK)
	elif i==3:
		# Open, cool silhouette with contrasting rust brown and a thin bright edge.
		for y in [-.087,-.026]:
			strap(Vector3(heel,y-.009,0),Vector3(-.018,y*.39,0),.044,.018,Color("636f73"),7,0,22)
		accent_shape(Vector3(heel,-.064,0),Vector3(.028,.137,.049),INK)
		silhouette([[-.063,.041,-.021,.034],[-.031,.066,-.038,.047],[.24,.066,-.038,.046],[length-.026,.066,-.014,.042],[length,.059,-.012,.035]],Color("42505a"),22,.91)
		silhouette([[-.036,-.006,-.04,.032],[.019,-.008,-.064,.037],[.156,-.008,-.06,.038],[.279,.002,-.033,.036]],Color("7e4833"),21,.44)
		accent_shape(Vector3(.004,-.096,0),Vector3(.059,.121,.064),Color("683725"),21,-.255)
		accent_shape(Vector3(.204,-.157,0),Vector3(.061,.265,.059),Color("2a343a"),MAG,.014)
		accent_shape(Vector3(.206,-.281,0),Vector3(.068,.021,.065),INK,MAG)
		if near_view:
			accent_shape(Vector3(.206,-.047,0),Vector3(.081,.102,.077),EDGE)
			accent_shape(Vector3(.252,.059,.0),Vector3(.218,.017,.066),Color("778689"))
			for side in [-1,1]:
				accent_shape(Vector3(.203,-.184,.030*side),Vector3(.032,.16,.004),Color("465258"),MAG,.014)
				accent_shape(Vector3(.008,.025,.048*side),Vector3(.035,.056,.009),INK)
			accent_shape(Vector3(end-.052,.035,0),Vector3(.073,.064,.061),INK)
			accent_shape(Vector3(.454,.008,.0),Vector3(.139,.021,.033),EDGE)

	else:
		var low=[-.14,-.111,-.089,0.,-.129,-.12,-.163,-.128][i]
		silhouette([[heel,.003,low,.039,.75],[heel+.043,.016,low+.003,.042],[heel*.51,.026,low+.018,.04],[heel*.23,.029,-.062,.032],[.037,.048,-.049,.033],[.09,.053,-.05,.04]],dark if i in [1,5] else cedar)
		accent_shape(Vector3(heel,(low+.003)*.5,0),Vector3(.021,.009-low,.086),EDGE,22,.075)
		if i<3:
			var upper=[.052,.027,.039][i]
			silhouette([[-.027,.023,-.046,.031],[.069,.043,-.063,.045],[.235,upper,-.061,.043],[length-.037,upper,-.017,width],[length,upper-.004,-.009,width,.79]],cedar)
			silhouette([[.009,.069,.004,.033],[.09,.091,-.003,.04],[.213,.081,.013,.041],[.279,.055,.014,.032]],EDGE,22)
			if i==0:
				silhouette([[.244,.056,.026,.033],[.278,.088,.018,.04],[.692,.073,.018,.04],[.769,.055,.022,.036]],lacquer)
				accent_shape(Vector3(.137,-.049,.0),Vector3(.121,.042,.063),EDGE)
			if i==0 and near_view:
				accent_shape(Vector3(.844,.012,0),Vector3(.165,.033,.039),EDGE)
				accent_shape(Vector3(.45,.034,0),Vector3(.348,.008,.079),dark,21)
			if i==1:
				silhouette([[.269,.053,.011,.029],[.304,.063,.01,.031],[.55,.058,.014,.032],[.612,.035,.02,.031]],tint(cedar,.85))
				if near_view:
					accent_shape(Vector3(.062,.035,.063),Vector3(.021,.035,.068),EDGE,HANDLE)
					oval(Vector3(.061,.007,.096),Vector3(.024,.024,.023),EDGE,7,0,HANDLE,8)
					accent_shape(Vector3(.71,.022,0),Vector3(.027,.079,.081),EDGE)
				accent_shape(Vector3(.172,.033,.046),Vector3(.192,.024,.016),SHINE)
				accent_shape(Vector3(.18,.033,-.046),Vector3(.192,.024,.016),SHINE)
			if i==2:
				accent_shape(Vector3(.132,-.09,0),Vector3(.095,.111,.063),EDGE,MAG,.1)
				accent_shape(Vector3(.134,-.143,0),Vector3(.097,.024,.064),INK,MAG,.1)
		else:
			var far=.412 if i==4 else .48
			silhouette([[-.025,.036,-.02,.04],[.011,.092,-.066,.046],[.335,.09,-.066,.056],[far,.063,-.052,.049]],EDGE,22)
			if i==4:
				silhouette([[.343,.05,-.042,.042],[.371,.053,-.084,.055],[.65,.042,-.056,.048],[length,.045,-.032,.04]],cedar)
				accent_shape(Vector3(.156,-.139,0),Vector3(.134,.187,.085),INK,MAG,.13)
				if near_view:
					for k in 3:accent_shape(Vector3(.123+.035*k,-.142,0),Vector3(.012,.144,.089),EDGE,MAG,.13)
			else:
				# A long, warm-grey graphic band. Readable from either side in pixel view.
				silhouette([[.302,.069,-.041,.051],[.395,.102,-.034,.058],[.493,.088,-.024,.059],[.97,.082,-.016,.052],[end-.098,.071,-.011,.043]],Color("555e5d"),22,.37)
				accent_shape(Vector3(.095,-.092,0),Vector3(.063,.144,.069),dark,21,-.19)
				silhouette([[.058,.039,-.102,.042],[.1,.06,-.13,.098],[.214,.06,-.13,.098],[.252,.039,-.102,.058]],Color("6d7054"),23,.81)
				accent_shape(Vector3(.158,.011,0),Vector3(.199,.023,.201),Color("393f36"))
				if near_view:
					for side in [-1,1]:
						for k in 7:
							accent_shape(Vector3(.513+.078*k,.042,(.059-.0011*k)*side),Vector3(.053,.038,.009),Color("161d22"))
						accent_shape(Vector3(.178,.058,.055*side),Vector3(.322,.017,.012),SHINE)
						accent_shape(Vector3(.15,-.037,.099*side),Vector3(.043,.124,.009),Color("998963"),23)
						strap(Vector3(.592,-.046,.044*side),Vector3(.998,-.009,.044*side),.019,.024,INK,7,0,22)
					accent_shape(Vector3(.714,.085,.0),Vector3(.504,.009,.071),Color("87918c"))

	# Broad, matte cloth marks survive the pixel filter and distance
	# reduction. Both mesh levels and the HUD use this same silhouette.
	var bands=[[.556],[.64,.699],[.401],[.337],[.487,.579],[.464],[.283,.334],[.436,.501]][i]
	var fabric=[Color("aa975f"),Color("5b6257"),Color("756841"),Color("41494c"),Color("988457"),Color("4e5b5c"),Color("85734e"),Color("766e48")][i]
	var height=[.106,.07,.092,.092,.138,.131,.129,.147][i]
	for x in bands:
		accent_shape(Vector3(x,.016,0.),Vector3(.074 if bands.size()==1 else .036,height,width*2.+.014),fabric,23)
	var start=length-.033
	silhouette([[start,.036+tip,.036-tip,tip],[end-.05,.036+tip,.036-tip,tip],[end,.036+tip,.036-tip,tip,.72]],EDGE,22,1.)
	if i==5:silhouette([[end-.115,.068,.001,.038],[end-.068,.087,-.012,.052],[end-.028,.09,-.015,.057],[end,.076,.0,.045]],INK,22,.86)
	if not near_view:return
	for x in [length-.018,length*.65] if i!=3 else [length-.018]:
		accent_shape(Vector3(x,.019,0),Vector3(.025,.094,.012+width*2),EDGE)
		accent_shape(Vector3(x+.009,.071,0),Vector3(.011,.013,.019+width*2),SHINE)
	accent_shape(Vector3(end-.07,.072,0),Vector3(.029,.048,.026),INK)
	accent_shape(Vector3(end-.07,.1,0),Vector3(.028,.01,.031),SHINE)
	accent_shape(Vector3(.059,.09,0),Vector3(.056,.026,.054),EDGE)
	for side in [-1,1]:
		accent_shape(Vector3(.124,.056,.043*side),Vector3(.116,.011,.007),SHINE)
		if i!=3:
			accent_shape(Vector3(heel+.038,-.049,.042*side),Vector3(.019,.013,.009),PALE)
			accent_shape(Vector3(heel+.102,-.019,.042*side),Vector3(.137,.01,.004),tint(cedar,1.22),21,.08)
	# Loose webbing. Vertex colours and a soft sway make it readable in motion.
	var point=Vector3(heel+.034,-.087,-.044)
	var loops=6 if i in [3,5] else 10
	var stop=Vector3(length-.04,-.028,-.046)
	for j in loops:
		var v=(j+1.)/loops
		var b=lerp(Vector3(heel+.034,-.087,-.044),stop,v)+Vector3(0.,-.151*sin(PI*v),-.037*sin(PI*v))
		strap(point,b,.013,.022,PALE if j in [0,loops-1] else CLOTH,7,0,SLING)
		point=b

# Generate the roster thumbnails from the same dressed meshes as the scene.
func card_image(mesh,id):
	var pixels=Image.create(320,96,false,Image.FORMAT_RGBA8)
	var arrays=mesh.surface_get_arrays(0)
	var pts=PackedVector2Array()
	for point in arrays[Mesh.ARRAY_VERTEX]:
		pts.append(Vector2(160+(point.x-mesh.get_aabb().get_center().x)*202.,30.-point.y*202.))
	var ids=arrays[Mesh.ARRAY_INDEX]
	for j in range(0,ids.size(),3):
		var a=pts[ids[j]]
		var b=pts[ids[j+1]]
		var c=pts[ids[j+2]]
		var lo=Vector2i(a.min(b).min(c).floor().max(Vector2.ZERO))
		var hi=Vector2i(a.max(b).max(c).ceil().min(Vector2(320,96)))
		for y in range(lo.y,hi.y):
			for x in range(lo.x,hi.x):
				if Geometry2D.point_is_inside_triangle(Vector2(x+.5,y+.5),a,b,c):
					pixels.set_pixel(x,y,Color.WHITE)
	pixels.generate_mipmaps()
	var pic=ImageTexture.create_from_image(pixels)
	if ResourceSaver.save(pic,"res://assets/company/card_%d.res"%id,ResourceSaver.FLAG_COMPRESS)!=OK:quit(2)
