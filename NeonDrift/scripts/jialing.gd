extends Node3D
## The city is fixed in the same metric space as the road. A single translation
## per 50 m origin shift keeps the distant river and the near platforms aligned.
const G=preload("res://scripts/geometry.gd")
const Arc=preload("res://scripts/arcology.gd")
const Zenith=preload("res://scripts/zenith.gd")
const Track=preload("res://scripts/track.gd")
const INK:=Color("1c243d")
const SLATE:=Color("334365")
const JADE:=Color("32f4e6")
const ICE:=Color("29bdff")
const PINK:=Color("ff167d")
const PURPLE:=Color("9438ff")
const STATION:=37050
const TRANSIT:=STATION-169
const BRIDGE:=37925
const FIRST:=33900
const LAST:=40000
const DEPTH:=38.
var material:=G.paint(preload("res://shaders/jialing.gdshader"))
var inverted:ShaderMaterial
var porcelain:=G.paint(preload("res://shaders/airliner.gdshader"))
var poses:Array[Transform3D]=[]
var lifter:MeshInstance3D
var couriers:Array[MeshInstance3D]=[]
var guide_side := 2
var flight_axis:Transform3D
var dock_axis:Transform3D
var skyway:=Track.Skyway.new()
var crown:MeshInstance3D
var boroughs:Array[MeshInstance3D]=[]
var rng:=RandomNumberGenerator.new()

func _pose(s:int) -> Transform3D:
	return poses[(s-FIRST)/25]

func _level(s:int) -> Transform3D:
	var f:=_pose(s)
	f.basis=Basis(Vector3.UP,atan2(f.basis.z.x,f.basis.z.z))
	return f

func _place(label:String,mesh:Mesh,f:Transform3D) -> MeshInstance3D:
	var piece:=G.place(self,label,mesh)
	piece.transform=f
	piece.visibility_range_end=1120.
	return piece

func _ready() -> void:
	hide()
	rng.seed=23019
	material.set_shader_parameter("metal",preload("res://assets/fleet/binder.png"))
	material.set_shader_parameter("bays",preload("res://assets/fleet/bays.png"))
	var route:=Track.new()
	route.story=true
	route.reset(0,FIRST-50.)
	var trunk:Array[Transform3D]=[]
	for k in range(int(FIRST/Track.STEP),int(LAST/Track.STEP)+1):
		var s:=k*Track.STEP
		var in_fork:=s>=Track.Skyway.FORK and s<=Track.Skyway.JOIN
		if k%10!=0 and not in_fork: continue
		route.advance(s)
		var f:=route.frame(s)
		f.origin+=Vector3(route.anchor_x,route.anchor_y,route.anchor_z)
		if k%10==0: poses.append(f)
		if in_fork: trunk.append(f)
	skyway.build(trunk,_level(Zenith.CENTER),Track.WING)
	_districts()
	_skyport()
	_crossing()
	_flyovers()
	_overhang()

func _overhang() -> void:
	inverted=material.duplicate()
	inverted.set_shader_parameter("suspended",true)
	dock_axis=_level(Zenith.CENTER).translated_local(Vector3.UP*Zenith.ALTITUDE).rotated_local(Vector3.RIGHT,PI)
	var engine:=Zenith.new()
	engine.spindle()
	crown=_place("InvertedHarbour",engine.mesh(inverted),dock_axis)
	crown.visibility_range_end=2100.
	for i in 2:
		var district:=Zenith.new()
		district.district(159.+i*102.,26+i*18,283+i,ICE if i==0 else PINK)
		var ring:=_place("SuspendedBank",district.mesh(inverted),dock_axis)
		ring.visibility_range_end=crown.visibility_range_end
		boroughs.append(ring)

func build_roads(asphalt:ShaderMaterial) -> void:
	var quays:=Zenith.new()
	var canyon:=Zenith.new()
	for side:float in [-1.,1.]:
		var shell:=Zenith.new()
		var tint:=Zenith.ICE if side<0. else PINK
		var arm:=skyway.lane(side)
		var deck:=shell.road(arm,Track.HALF,asphalt,tint)
		var compatibility := RenderingServer.get_current_rendering_method()=="gl_compatibility"
		var strip_mesh := G.road_surface(deck,Vector2(Track.Skyway.FORK,side*3.)) if compatibility else deck
		var strip:=_place("SkyStreet",strip_mesh,Transform3D.IDENTITY)
		if not compatibility:
			strip.set_instance_shader_parameter("deck_route",Vector2(side,2.))
			strip.set_instance_shader_parameter("span_start",Track.Skyway.FORK)
		strip.visibility_range_end=crown.visibility_range_end
		var verge:=_place("SkyVerge",shell.mesh(material),Transform3D.IDENTITY)
		verge.visibility_range_end=crown.visibility_range_end
		quays.quay(side)
		canyon.canyon(side)
		for i in 2:
			var building:=Zenith.new()
			building.passage(tint,i==1)
			var hall:=_place("ThroughTower%d_%d"%[int(side),i],building.mesh(inverted),arm.poses[arm.passages[i]])
			hall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var ceiling:=_level(Zenith.CENTER).rotated_local(Vector3.RIGHT,PI)
	_place("GlassCanyon",canyon.mesh(inverted),ceiling.translated_local(Vector3.DOWN*110.))
	var quay:=_place("UpperQuay",quays.mesh(inverted),ceiling.translated_local(Vector3.DOWN*156.))
	quay.visibility_range_end=crown.visibility_range_end

func advance(path:Track,s:float,sky,center:Vector3,light:float,time:=0.) -> void:
	visible=path.district(s) and s>=FIRST+100 and s<LAST
	if not visible: return
	position=-_pose(roundi(path.anchor*Track.STEP)).origin
	material.set_shader_parameter("flash",light)
	material.set_shader_parameter("clock",time)
	if s>36700.:
		inverted.set_shader_parameter("flash",light)
		inverted.set_shader_parameter("clock",time)
		var orientation:=dock_axis.basis
		crown.basis=orientation*Basis(Vector3.UP,.19*time)
		boroughs[0].basis=orientation*Basis(Vector3.UP,.048*time)
		boroughs[1].basis=orientation*Basis(Vector3.UP,-.031*time)
	# Time the crossing to the approach, including a 950 km/h overdrive pass.
	var x:=clampf((s-TRANSIT)*.407,-204.,204.)
	material.set_shader_parameter("crossing",x)
	porcelain.set_shader_parameter("flash",light)
	porcelain.set_shader_parameter("crossing",x)
	porcelain.set_shader_parameter("clock",time)
	var arc:=exp(-x*x*.00031)
	lifter.transform=flight_axis.translated_local(Vector3(x,-5.1*arc,-4.2*arc)).rotated_local(Vector3.RIGHT,.52*arc).rotated_local(Vector3.BACK,.006*x*arc)
	for j in couriers.size():
		var side:=int([1,-1,0][j])
		var guiding:=s>37400. and side==guide_side
		couriers[j].set_instance_shader_parameter("guide",1. if guiding else 0.)
		if s>37400. and (j<2 or guiding):
			var lead:=lerpf(83.+j*9.,62.,smoothstep(38500.,38750.,s))
			var at:=skyway.ahead(s,side,lead)
			var line:=Track.WING+56.*(1.-smoothstep(38100.,38510.,at))+135.*smoothstep(39460.,39780.,at)
			var h:=12.7+51.*(1.-smoothstep(38140.,38545.,at))+61.*smoothstep(39450.,39780.,at)
			if j==2:
				h+=9.-10.*Track.window(at,38700.,38880.,39240.,39460.)
			else:
				h-=2.1*Track.window(at,38934.,38992.,39108.,39166.)
			var f:=path.frame(at,side*line).translated_local(Vector3.UP*h)
			f.origin-=position
			couriers[j].transform=f.rotated_local(Vector3.UP,PI*.5).scaled_local(Vector3.ONE*.35)
			continue
		var p:=Vector3((35445.-s)*.37+j*28.,17.+j*7.,j*12.)
		var f:=_level(35575).translated_local(p).rotated_local(Vector3.UP,PI-.36)
		couriers[j].transform=f.rotated_local(Vector3.RIGHT,-.46).scaled_local(Vector3.ONE*(.21+.073*j))
	var waterline:=position.y+_pose(BRIDGE).origin.y-DEPTH-center.y
	var view:=Track.window(s,34800.,35150.,39300.,39650.)
	sky.floor_grid.position.y=lerpf(sky.floor_grid.position.y,waterline,view)

func _towers() -> Mesh:
	var m:=Arc.new()
	for k in 11:
		var h:=rng.randf_range(80.,268.)
		var w:=rng.randf_range(20.,39.)
		var p:=Vector3(rng.randf_range(-63.,63.),-128.,(k-5)*27.)
		m.tower(p,w*.5,13.,h+128.,k,rng.randf())
	return m.mesh(material)

func _blade(k:int) -> Mesh:
	var m:=Arc.new()
	m.terrace(k,[PINK,ICE,PURPLE,JADE][k])
	return m.mesh(material)

func _districts() -> void:
	var blocks:=[_towers(),_towers(),_towers()]
	var blades:=[_blade(0),_blade(1),_blade(2),_blade(3)]
	for s in range(35200,39551,250):
		for side:float in [-1.,1.]:
			var f:=_pose(s)
			f.basis=Basis.IDENTITY
			f.origin.x+=side*rng.randf_range(310.,435.)
			f.origin.y-=rng.randf_range(72.,180.)
			if absi(s-Zenith.CENTER)<790:
				f.origin.x+=side*maxf(0.,558.-side*(f.origin.x-_pose(Zenith.CENTER).origin.x))
			_place("Highrise",blocks[rng.randi()%3],f)
	# Stagger vertical clusters on opposite banks. Open water between
	# shelves keeps the change of altitude visible through the bends.
	for s in [35250,35400,35725,35975,36125,36400,36575,37300,37500,38300,38500,38750,39100]:
		var side:float=-1. if s in [35250,35400,35725,36400,36575,37300,38500,38750] else 1.
		for j in 3:
			var f:=_level(s+j*25)
			var setback:=(77. if s>=38300 else 51.)+j*32.
			f.origin+=f.basis.x*side*setback
			f.origin.y+=-19.+j*14.+rng.randf_range(-13.,9.)
			f.basis=f.basis.rotated(Vector3.UP,-side*(.84+j*.14))
			var blade:Mesh=blades[(j+s/25)%4]
			# Leave space for the rotating skyline above the lower quays.
			if s>=38500:
				var height:=(24. if s>=39100 else -32.)
				f.origin.y=minf(f.origin.y,_level(Zenith.CENTER).origin.y+height-blade.get_aabb().end.y)
			_place("Terrace",blade,f)

func _ferry() -> Mesh:
	var shell:=preload("res://scripts/airliner.gd").new()
	porcelain.set_shader_parameter("orm",preload("res://assets/fleet/orm.png"))
	porcelain.set_shader_parameter("relief",preload("res://assets/fleet/relief.png"))
	return shell.build(porcelain)

func _skyport() -> void:
	var m:=Arc.new()
	var axis:=_level(STATION).translated_local(Vector3(0.,32.,35.)).rotated_local(Vector3.UP,.33)
	for side:float in [-1.,1.]:
		m.dock(Vector3(side*91.,0.,0.),side,PINK if side<0. else ICE)
	_place("SlipDocks",m.mesh(material),axis)
	var hull:=_ferry()
	lifter=_place("Ray",hull,axis)
	lifter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	flight_axis=axis
	# Smaller couriers upstream establish scale and traffic direction.
	for j in 3:
		var node:=_place("Courier",hull,_level(35575))
		couriers.append(node)
	var passway:=G.new()
	for side:float in [-1.,1.]:
		var foot:=Vector3(19.*side,-99.,0.)
		passway.box(foot+Vector3.UP*112.,Vector3(11.,225.,57.),Color(.12,.36,.92),2)
		for j in 6:
			var p:=Vector3(side*12.7,0.,25.-j*10.)
			passway.box(p,Vector3(1.,36.,2.6),INK)
			passway.beam(p+Vector3.UP*9.,p+Vector3(-side*6.,16.,0.),1.44,SLATE,0)
			passway.beam(p+Vector3.UP*9.+Vector3.BACK*.9,p+Vector3(-side*6.,16.,.9),.35,JADE)
			passway.beam(p+Vector3.UP*16.,p+Vector3(-side*9.,16.,0.),.27,ICE)
	passway.box(Vector3(0.,52.,0.),Vector3(28.,70.,55.),Color(.36,.6,.91),2)
	_place("Undercroft",passway.mesh(material),_level(STATION+50))

func _crossing() -> void:
	var m:=Arc.new()
	for side:float in [-1.,1.]:
		var foot:=Vector3(side*7.,-48.,0.)
		var knee:=Vector3(side*23.,8.,0.)
		var peak:=Vector3(side*2.1,114.,0.)
		var knuckle:=Vector3(side*18.3,48.,0.)
		var arc:=[foot,knee,knuckle,peak]
		for j in 3:
			var a:Vector3=arc[j]
			var b:Vector3=arc[j+1]
			var axis:=(b-a).normalized()
			var edge_axis:=axis.cross(Vector3.BACK).normalized()
			var frame:=Basis(edge_axis,axis,Vector3.BACK)
			m.casing((a+b)*.5,Vector3(7.5,a.distance_to(b)+1.,10.),SLATE,frame)
			m.beam(a+Vector3.BACK*5.06,b+Vector3.BACK*5.06,2.15,INK,0,.29)
			for edge:float in [-1.,1.]:
				var inset:=edge_axis*edge*2.37+Vector3.BACK*5.15
				m.beam(a+inset,b+inset,.34,PINK)
				var lip:=inset+edge_axis*edge*.63
				m.beam(a+lip,b+lip,.67,Arc.LIP,0)
			for k in 6:
				var p:=a.lerp(b,k/6.)+Vector3.BACK*5.16
				m.beam(p-edge_axis*2.28,p+edge_axis*2.28,.24,PURPLE)
				m.casing(p+Vector3.BACK*.21,Vector3(2.93,1.15,.57),Arc.RIB,frame)
		m.box(peak+Vector3.UP*2.,Vector3(6.,1.,9.),ICE,1)
		for end:float in [-1.,1.]:
			for i in 16:
				var root:=Vector3(side*15.,.35,end*(33.+i*10.9))
				var head:=knuckle.lerp(peak,.036+i*.058)+Vector3.BACK*end*4.9
				var tint:=PINK.lerp(PURPLE,i/16.) if i%4 else ICE
				m.beam(root,head,.29,tint)
				m.socket(root,head,tint)
		for j in range(-10,10):
			var a:=Vector3(side*15.,0.,j*20.)
			m.beam(a,a+Vector3.BACK*20.,.93,SLATE,0)
			m.beam(a+Vector3.UP*.52,a+Vector3(0.,.52,20.),.24,PINK)
			m.beam(a,a+Vector3(0.,-6.,10.),1.2,SLATE,0)
			m.beam(a+Vector3(0.,-6.,10.),a+Vector3.BACK*20.,1.2,SLATE,0)
			m.beam(a+Vector3.DOWN*6.,a+Vector3(0.,-6.,20.),1.4,SLATE,0)
	m.box(Vector3(0.,-4.,0.),Vector3(33.,4.,405.),INK)
	m.casing(Vector3(0.,-56.,0.),Vector3(28.,29.,24.),INK)
	m.casing(Vector3(0.,38.,0.),Vector3(35.,5.7,4.6),SLATE)
	var tower:=_place("RiverBridge",m.mesh(material),_level(BRIDGE))

func _flyovers() -> void:
	# Tangled ramps thread above and below the hillside descent. Each crossing
	# stays level while the race surface loses height underneath it.
	for station:int in [35550,35975,36200,36500,37500,38475]:
		var m:=G.new()
		var high:=station in [36200,36500]
		var y:=26. if high else -23.
		var slope:=.38 if station%3 else -.37
		var prev:Vector3
		for j in range(-24,25):
			var x:=j*14.
			var p:=Vector3(x,y+.027*x,slope*x+sin(x*.009)*55.)
			if j> -24:
				m.beam(prev,p,2.8,SLATE,0,14.6)
				for side:float in [-1.,1.]:
					var lip:=Vector3(0.,1.78,side*7.)
					m.beam(prev+lip,p+lip,.88,INK,0)
					m.beam(prev+lip+Vector3.UP*.56,p+lip+Vector3.UP*.56,.27,PINK if high else ICE)
			if j%4==2 or j%4== -2:
				m.box(p+Vector3.DOWN*96.,Vector3(3.8,192.,5.9),SLATE)
				for side:float in [-1.,1.]:
					m.beam(p+Vector3.DOWN*10.,p+Vector3(side*6.,-1.,0.),1.7,SLATE,0,4.)
			prev=p
		_place("Interchange",m.mesh(material),_level(station))
