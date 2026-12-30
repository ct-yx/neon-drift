extends Node3D
## The same harbour hull, with a sliding ventral bay. The release station,
## impact marker and collection test all refer to the same point on the road.
const G=preload("res://scripts/geometry.gd")
const Track=preload("res://scripts/track.gd")
const COUNT:=10
const LEAD:=65.
const AMBER:=Color("ffae31")
var ferry:=Node3D.new()
var hull:MeshInstance3D
var doors:Array[MeshInstance3D]=[]
var cargo:Array[MeshInstance3D]=[]
var beam:MeshInstance3D
var taken:=0
var first_taken:=-1
var released:=0
var lane:=0.
var swing:=0.
var spark:=0.
var sounding:=false
var clock:=0.
var broadcast:=false

func setup(city,art) -> void:
	add_child(ferry)
	hull=G.place(ferry,"Kestrel",city.couriers[0].mesh)
	hull.transform=Transform3D(Basis(Vector3.UP,PI*.5).scaled(Vector3.ONE*.59),Vector3.ZERO)
	hull.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var bay:=G.new()
	bay.casing(Vector3(0.,-2.86,0.),Vector3(5.4,1.55,8.7),Color("202442"))
	for side:float in [-1.,1.]:
		var panel:=G.new()
		for i in 9:
			var z:=(i-4)*.86
			panel.casing(Vector3(0.,0.,z),Vector3(2.31,.34,.84),Color("8899b8") if i%3 else Color("344166"))
			panel.beam(Vector3(-side*.99,-.215,z-.3),Vector3(-side*.99,-.215,z+.3),.11,AMBER)
		var door:=G.place(ferry,"CargoDoor",panel.mesh(city.porcelain))
		doors.append(door)
		for j in 4:
			var point:=Vector3(side*(.4+j*.41),-3.69,0.)
			bay.beam(point+Vector3.FORWARD*3.5,point+Vector3.BACK*3.5,.24,AMBER)
	G.place(ferry,"LoadingBay",bay.mesh(city.porcelain))
	var shaft:=CylinderMesh.new()
	shaft.top_radius=1.36
	shaft.bottom_radius=3.7
	shaft.height=1.
	shaft.cap_bottom=false
	shaft.cap_top=false
	shaft.radial_segments=40
	shaft.material=G.paint(preload("res://shaders/delivery.gdshader"))
	beam=G.place(ferry,"DropLight",shaft)
	beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gem_mesh: Mesh = art.designs[&"cell"]
	var amber: ShaderMaterial = gem_mesh.surface_get_material(0).duplicate()
	amber.set_shader_parameter("amber",1.)
	for j in COUNT:
		var gem:=G.place(self,"Delivery",gem_mesh)
		gem.material_override = amber
		cargo.append(gem)
	clear()

func clear() -> void:
	hide()
	ferry.hide()
	for c in cargo: c.hide()

func begin(e) -> void:
	show()
	taken=0
	first_taken=-1
	released=0
	broadcast=false
	sounding=false
	spark=0.
	clock=0.
	lane=e.bias if e.bias!=0. else 3.05*e.side
	swing=sin(e.phase)*(1.1 if e.bias!=0. else 2.65)

func x_at(t:float) -> float:
	return lane+swing*sin(clampf(t,0.,1.)*PI)

func fly(game,e,old:float,s:float,dt:float) -> bool:
	var d:float=s-e.start
	var reach:float=e.length
	var ship:=d+LEAD
	var arrival:=smoothstep(-335.,-38.,ship)
	var departure:=smoothstep(reach-4.,reach+69.,ship)
	var aperture:=Track.window(ship,-74.,-4.,reach,reach+54.)
	var side:float=e.side
	var high:=11.24+30.*(1.-arrival)+47.*departure
	var x:=x_at(ship/reach)+side*(1.-arrival)*38.-side*departure*50.
	var course:Track=game.road.course
	clock+=dt
	spark=maxf(0.,spark-dt*4.6)
	ferry.visible=ship>=-335. and ship<reach+69.
	if ferry.visible:
		var f:=course.frame(s+LEAD,x)
		ferry.transform=f.translated_local(Vector3.UP*high).rotated_local(Vector3.BACK,
				side*(.23*(1.-arrival)-.45*departure)+.033*sin(clock*2.3))
		hull.set_instance_shader_parameter("guide",.17+.24*aperture)
		for j in 2:
			var sign_x:=j*2.-1.
			doors[j].position=Vector3(sign_x*(1.17+2.18*aperture),-3.98+.14*aperture,0.)
			doors[j].rotation.z=sign_x*.26*aperture
		beam.visible=aperture>.02
		beam.scale=Vector3(1.,high-3.94,1.)
		beam.position.y=-(high+3.94)*.5
		beam.set_instance_shader_parameter("open_bay",aperture)
		beam.set_instance_shader_parameter("seconds",clock)
		if ship>=-244. and not broadcast:
			Audio.play_once(&"overflight",-5.)
			broadcast=true
		if ship>=-35. and not sounding:
			Audio.play_once(&"slingshot",-7.)
			sounding=true
	var pilot=game.pilot
	for i in COUNT:
		var gem:=cargo[i]
		var t:=i/float(COUNT-1)
		var gap:=reach*t-d
		var gx:=x_at(t)
		var age:=LEAD-gap
		gem.visible=age>=0. and gap>0.
		if age<0.: continue
		released=maxi(released,i+1)
		if gap>0.:
			var fall:=clampf(age/39.,0.,1.)
			var h:=1.24+6.08*(1.-fall*fall)+.35*maxf(0.,sin((age-39.)*.24))*smoothstep(39.,44.,age)
			gem.transform=course.frame(s+gap,gx).translated_local(Vector3.UP*h).rotated_local(Vector3.UP,clock*3.5+i).scaled_local(Vector3.ONE*1.23)
		elif old<s+gap and s>old:
			var at_x:=lerpf(game.traffic.prev_x,pilot.lateral,(s+gap-old)/(s-old))
			if absf(at_x-gx)<1.96 and pilot.air<2. and pilot.deck<.2:
				if taken==0: first_taken=i
				taken+=1
				spark=1.
				game.arcade.reward(&"cargo",s,gx)
	var mat:ShaderMaterial=game.road.asphalt
	mat.set_shader_parameter("delivery",Vector4(-d,reach,lane,swing))
	mat.set_shader_parameter("ferry",Vector4(x,LEAD,arrival*(1.-departure),aperture))
	return spark>.05
