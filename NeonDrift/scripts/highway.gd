extends Node3D
const Geo = preload("res://scripts/geometry.gd")
const Track = preload("res://scripts/track.gd")
const COUNT := 24
const Furniture = preload("res://scripts/furniture.gd")
const PINK := Color("ff146a")
const DARK := Color("241b43")
var course := Track.new()
var compatibility := RenderingServer.get_current_rendering_method()=="gl_compatibility"
var span_meshes := {}
var span_routes := PackedVector4Array()
var ribbon_texture := ImageTexture.new()
var joint_texture := ImageTexture.new()
var props := Furniture.new()
var asphalt := Geo.paint(preload("res://shaders/road.gdshader"))
var skylight := Geo.paint(preload("res://shaders/observation.gdshader"))
var warning := Geo.paint(preload("res://shaders/hazard.gdshader"))
var enamel := Geo.paint(preload("res://shaders/paint.gdshader"))
const Director = preload("res://scripts/director.gd")
const BARRIERS := Director.POPULATION+Director.FIELD
var director := Director.new()
class Span:
	var deck: MeshInstance3D
	var siding: MeshInstance3D
	var ribs: MeshInstance3D
	var detail: MeshInstance3D
	var wings: Array[MeshInstance3D] = []

var tiles: Array[Span] = []
var center := Transform3D.IDENTITY
var shapes: Array[BoxShape3D] = []
var shells: Array[ArrayMesh] = []
var faces: Array[ArrayMesh] = []
class Barrier:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shell := MeshInstance3D.new()
	var panel := MeshInstance3D.new()
	var station := 0.0
	var center := 0.0
	var half := 0.0
	var serial := 0
	var yaw := 0.

var barriers: Array[Barrier] = []

const HIGH := 11900.
const HIGH_PREVIEW:=650.
const GAPS := Track.BRIDGES
var deck_finish:=Geo.paint(preload("res://shaders/sky_deck.gdshader"))
var flyover: MeshInstance3D
const SKY_LENGTH := 1120
# Left, right, left. Each change leaves over a second at maximum speed.
const HURDLES := [210.,560.,910.]
var sky_cells: Array[MeshInstance3D] = []

func upper_contacts(previous:float, u:float, pilot, bus) -> void:
	for bar in HURDLES:
		if previous<bar and u>=bar:
			var side:=opening(bar)
			if (pilot.lateral-4.2)*side<.22:
				bus.event.emit(&"clip",&"hurdle",HIGH+bar,pilot.lateral,0.)
				bus.side_contact(4.2-side*1.6,pilot.lateral,.53)
				bus.energy=maxf(0.,bus.energy-8.)
			else:
				bus.reward(&"upper",HIGH+bar,pilot.lateral)
				bus.event.emit(&"scene",&"bar",HIGH+bar,pilot.lateral,0.)
				bus.extend_burst(&"slalom",.72)
	for cell in sky_cells:
		var at := -cell.position.z
		if previous<at and u>=at and absf(pilot.lateral-cell.position.x)<1.65 and absf(pilot.air+1.-(cell.position.y-elevation(at)))<1.75:
			cell.hide()
			bus.reward(&"cell",HIGH+at,cell.position.x)


static func elevation(u:float) -> float:
	return 8.*smoothstep(0.,110.,u)*(1.-smoothstep(SKY_LENGTH-110.,SKY_LENGTH,u))

static func opening(bar:float) -> float:
	return 1. if bar==HURDLES[1] else -1.

static func energy_line(u:float) -> float:
	var phase:float=(u-HURDLES[0])/(HURDLES[1]-HURDLES[0])
	return 4.2-1.71*cos(PI*phase)*smoothstep(34.,129.,u)*(1.-smoothstep(SKY_LENGTH-110.,SKY_LENGTH-13.,u))

func _build_upper() -> void:
	var g := Geo.new()
	var asphalt_top := Geo.new()
	for j in SKY_LENGTH/10:
		var a := elevation(j*10.)
		var b := elevation(j*10.+10.)
		var center := Vector3(4.2,(a+b)*.5-.13,-j*10.-5.)
		var rot := Basis(Vector3.RIGHT,atan2(b-a,10.))
		asphalt_top.box(center,Vector3(6.8,.28,10.1),Color.WHITE,0,rot)
		for side in [-1.,1.]:
			g.casing(center+rot*Vector3(side*3.22,-.07,4.),Vector3(.55,.46,.74),Color("444766"),rot)
			g.box(center+rot*Vector3(side*3.11,.168,4.),Vector3(.11,.04,.41),Color("99ccff"),1,rot)
			g.casing(center+rot*Vector3(side*3.33,.12,0),Vector3(.14,.13,10.),Color("414e68"),rot)
	flyover = Geo.place(self,"SkyRoute",g.mesh(director.art.enamel))
	deck_finish.set_shader_parameter("alloy",preload("res://assets/fleet/binder.png"))
	Geo.place(flyover,"Matte",asphalt_top.mesh(deck_finish)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var rails := Geo.new()
	for bar in HURDLES:
		var pos := Vector3(4.2,elevation(bar),-bar)
		var sign_x:=opening(bar)
		var block:=pos+Vector3(-2.04*sign_x,.81,0.)
		rails.casing(block,Vector3(2.68,1.54,.6),Color("591534"))
		for y:float in [-.62,.62]:
			rails.box(block+Vector3(0.,y,.31),Vector3(2.62,.105,.065),Color("ff2041"),2)
		for j in range(-1,2):
			var link:=block+Vector3(j*.72,0.,.35)
			for y:float in [-.43,.43]:
				rails.beam(link+Vector3(-sign_x*.22,y,0.),link+Vector3(sign_x*.22,0.,0.),.13,Color("ffb573"),2)
		rails.box(pos+Vector3(sign_x*3.19,.78,0.),Vector3(.13,1.59,.25),Color("30ffb1"),2)
		rails.box(pos+Vector3(sign_x*1.49,.062,0.),Vector3(3.12,.04,.4),Color("30ffb1"),2)
	deck_finish.set_shader_parameter("hurdles",Vector3(HURDLES[0],HURDLES[1],HURDLES[2]))
	Geo.place(flyover,"Hurdles",rails.mesh(director.art.enamel))
	for step in range(34,SKY_LENGTH-22,12):
		var cell := Geo.place(flyover,"SkyCell%d"%step,director.art.designs[&"cell"])
		var h := 1.16
		cell.position = Vector3(energy_line(step),elevation(step)+h,-step)
		cell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		sky_cells.append(cell)
	flyover.hide()

func _ready() -> void:
	if compatibility:
		span_routes.resize(COUNT)
		for mat in [asphalt,skylight,props.paint,props.glass]:
			mat.set_shader_parameter("ribbon_texture",ribbon_texture)
			mat.set_shader_parameter("joint_texture",joint_texture)
	for mat in [asphalt,skylight,props.paint,props.glass]:
		mat.set_shader_parameter("half_road",Track.HALF)
		mat.set_shader_parameter("flare",Track.FLARE)
	asphalt.set_shader_parameter("court",Vector4(Track.FAN,Track.SPLIT,Track.JOIN,Track.THROAT))
	asphalt.set_shader_parameter("supply",Track.Book.REPAIRS[0].back())
	asphalt.set_shader_parameter("aggregate",preload("res://assets/fleet/aggregate.png"))
	asphalt.set_shader_parameter("runoff",preload("res://assets/fleet/film.png"))
	asphalt.set_shader_parameter("binder",preload("res://assets/fleet/binder.png"))
	skylight.set_shader_parameter("binder",preload("res://assets/fleet/binder.png"))
	var deck := PlaneMesh.new()
	deck.size = Vector2(Track.HALF*2,Track.SEGMENT)
	deck.material = asphalt
	deck.subdivide_depth = Track.STRIDE-1
	for i in COUNT:
		var tile := Span.new()
		var root := Node3D.new()
		root.name = "Span%02d" % i
		add_child(root)
		tiles.append(tile)
		tile.deck = Geo.place(root,"Deck",deck)
		tile.siding = Geo.place(root,"Structure",props.open)
		tile.ribs = Geo.place(root,"LightRibs",props.ribs)
		tile.detail = Geo.place(root,"Landmark",props.portal)
		if i<16:
			for side:float in [-1.,1.]:
				for shape in [deck,props.open]:
					var wing:=Geo.place(root,"Wing%d"%tile.wings.size(),shape)
					wing.extra_cull_margin=1250.
					if compatibility:
						wing.mesh = _span_mesh(shape,i,side*2.)
					else:
						wing.set_instance_shader_parameter("span_start",i*Track.SEGMENT)
						wing.set_instance_shader_parameter("deck_route",Vector2(side,1.))
					wing.hide()
					tile.wings.append(wing)
		for part: MeshInstance3D in [tile.deck,tile.siding,tile.ribs,tile.detail]:
			part.extra_cull_margin = 1250.
			if not compatibility:
				part.set_instance_shader_parameter("span_start",i*Track.SEGMENT)
		if compatibility:
			tile.deck.mesh = _span_mesh(deck,i,1.)
			tile.siding.mesh = _span_mesh(props.open,i,1.)
			tile.ribs.mesh = _span_mesh(props.ribs,i,0.)
			tile.detail.mesh = _span_mesh(props.portal,i,0.)
	for i in 4:
		_build_block(i)
	for i in BARRIERS:
		var b := Barrier.new()
		b.body.name = "Barricade%02d" % i
		b.body.collision_layer = 2
		b.body.collision_mask = 0
		b.collider.name = "Solid"
		b.shell.name = "Armour"
		b.panel.name = "Warning"
		b.shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b.body)
		b.body.add_child(b.collider)
		b.body.add_child(b.shell)
		b.body.add_child(b.panel)
		barriers.append(b)
	_build_upper()
	director.name = "Director"
	add_child(director)

func _build_block(variant: int) -> void:
	var width := (1 + variant%2)*Track.WIDTH-.38
	var height := 1.85 if variant < 2 else 2.65
	var shape := BoxShape3D.new()
	shape.size = Vector3(width,height,1.6)
	shapes.append(shape)
	var batch := Geo.new()
	batch.box(Vector3.ZERO,shape.size,DARK)
	for side: float in [-1.,1.]:
		var x := side*(width*.5-.125)
		batch.box(Vector3(x,0,0),Vector3(.22,height+.08,1.77),Color("592151"))
		batch.box(Vector3(x,0,.907),Vector3(.106,height,.055),PINK,1)
		batch.box(Vector3(x,height*.5+.054,0),Vector3(.24,.081,1.6),Color("ff6838"),1)
		batch.box(Vector3(0,side*(height*.5-.096),.811),Vector3(width,.088,.086),PINK,1)
		for k in 3:
			batch.box(Vector3(side*width*.501,0,k*.44-.44),Vector3(.04,height*.80,.13),PINK,1,Basis(Vector3.RIGHT,.21))
	shells.append(batch.mesh(enamel))
	batch = Geo.new()
	var span := width*.5-.25
	var h := height*.5-.19
	batch.quad(Vector3(-span,-h,.82),Vector3(span,-h,.82),Vector3(span,h,.82),Vector3(-span,h,.82),Color.WHITE)
	faces.append(batch.mesh(warning))

func reset(seed_value: int, start := 0.) -> void:
	for cell in sky_cells: cell.show()
	course.reset(seed_value,start)
	_publish_road()
	for b in barriers:
		b.station = -INF
		b.body.collision_layer = 0
		b.body.visible = false
	advance(start,0.,0.,0.)

func place_wall(b: Barrier, s: float, x: float, variant: int, yaw: float) -> void:
	b.station = s
	b.center = x
	b.body.collision_layer = 2
	b.collider.shape = shapes[variant]
	b.half = shapes[variant].size.x*.5
	b.shell.mesh = shells[variant]
	b.panel.mesh = faces[variant]
	b.yaw = yaw
	_align(b)

func _align(b: Barrier) -> void:
	var pose := course.frame(b.station,b.center)
	pose.origin += pose.basis.y*((b.collider.shape as BoxShape3D).size.y*.5+.045)
	b.body.transform = pose.rotated_local(Vector3.UP,b.yaw)

func _span_mesh(shape: Mesh, index: int, route: float) -> Mesh:
	if not compatibility:
		return shape
	if not span_meshes.has(shape):
		span_meshes[shape] = {}
	var coords := Vector2(index*Track.SEGMENT,route)
	var variants: Dictionary = span_meshes[shape]
	if not variants.has(coords):
		variants[coords] = Geo.road_surface(shape,coords)
	return variants[coords]

func _upload_track(texture: ImageTexture, samples: PackedVector4Array) -> void:
	var image := Image.create_from_data(samples.size(),1,false,Image.FORMAT_RGBAF,samples.to_byte_array())
	if texture.get_width()==0:
		texture.set_image(image)
	else:
		texture.update(image)

func _publish_joints() -> void:
	if compatibility:
		_upload_track(joint_texture,course.joints+span_routes)
	else:
		for mat in [asphalt,skylight,props.paint,props.glass]:
			mat.set_shader_parameter("joints",course.joints)

func _publish_ribbon() -> void:
	_publish_joints()
	if compatibility:
		_upload_track(ribbon_texture,course.ribbon)
	else:
		for mat in [asphalt,skylight,props.paint,props.glass]:
			mat.set_shader_parameter("ribbon",course.ribbon)
	skylight.set_shader_parameter("offset",fposmod(course.anchor*Track.STEP,50.))

func _publish_road() -> void:
	var base := course.anchor*Track.STEP
	if compatibility:
		for j in COUNT:
			span_routes[j].x = 1. if course.split(base+j*Track.SEGMENT) else 0.
	_publish_ribbon()
	var events=get_parent().events
	var overlook:=(course.city==0 and base<5050.) or course.finale(base)>-1400.
	for j in COUNT:
		var tile := tiles[j]
		var station := base+j*Track.SEGMENT
		var feature := course.kind(station)
		var void_span:=course.open_gap(station)
		tile.deck.visible = (j<16 or overlook) and not void_span
		tile.siding.visible = (j<13 or (overlook and j<20)) and not void_span
		tile.ribs.visible = feature==Track.TUNNEL and j<12
		tile.detail.visible = feature==Track.OPEN and j<11 and (not course.district(station) or (station<29850. and (station<9700. or fmod(station,10000.)<9600.)))
		if j>=16 and not overlook:
			continue
		var split:=course.split(station)
		var route:=Vector2(0.,1. if split else 0.)
		if not compatibility:
			tile.deck.set_instance_shader_parameter("deck_route",route)
			tile.siding.set_instance_shader_parameter("deck_route",route)
		for k in tile.wings.size():
			tile.wings[k].visible=split and not course.overhead(station) and (k%2==0 or j<13)
			if k%2==0:
				var pane:=course.divided(station) and course.freight and absf(station+25.-(course.fork+course.merge)*.5)<100.
				var side:=1. if k==2 else -1.
				tile.wings[k].material_override=skylight if pane and side==course.express else null
		if tile.detail.visible and course.custom_span(station): tile.detail.hide()
		# Keep the flight path of supply ships clear of overhead gantries.
		if tile.detail.visible and events:
			for stop in events.schedule:
				if stop.kind==events.DROP and station>stop.start-240. and station<stop.end()+160.:
					tile.detail.hide()
					break
				if stop.kind in [events.GRID,events.PULSE] and station>stop.start-450. and station<stop.end()+80.:
					tile.detail.hide()
					break
		if feature == Track.TUNNEL:
			tile.siding.mesh = _span_mesh(props.tunnel,j,1.)
		elif feature == Track.BRIDGE:
			tile.siding.mesh = _span_mesh(props.bridge,j,1.)
		else:
			tile.siding.mesh = _span_mesh(props.open,j,1.)
			var index := floori(station/Track.SEGMENT)
			if posmod(index,6)==1:
				tile.detail.mesh = _span_mesh(props.portal,j,0.)
			elif posmod(index,3)==0:
				tile.detail.visible = false
			else:
				tile.detail.mesh = _span_mesh(props.monuments[posmod(index,4)],j,0.)

func nearest(distance: float) -> Barrier:
	var first: Barrier
	for b in barriers:
		if b.station > distance-3.8 and (first == null or b.station < first.station):
			first = b
	return first

func advance(distance: float, elapsed: float, lateral: float, power: float, altitude:=0.) -> void:
	var folding:=course.unfolding
	var moved := course.advance(distance)
	if moved:
		_publish_road()
	elif folding or course.unfolding or course.cascade(distance):
		_publish_ribbon()
	elif course.moving(distance):
		_publish_joints()
	center = course.frame(distance)
	flyover.visible = course.district(distance) and distance>HIGH-HIGH_PREVIEW and distance<HIGH+SKY_LENGTH+30.
	if flyover.visible:
		var mark := clampf(distance,HIGH,HIGH+SKY_LENGTH)
		flyover.transform = course.frame(mark).translated_local(Vector3.BACK*(mark-HIGH))
	asphalt.set_shader_parameter("story_s",distance if course.district(distance) else -10000.)
	position = -center.origin
	for b in barriers:
		if b.station == -INF:
			continue
		if moved or folding or course.unfolding:
			_align(b)
		b.body.visible = b.station < distance+380. and b.body.collision_layer!=0
		# The moving origin changes the world pose every tick. A second physics
		# step before the next draw must sweep against this pose, not the last
		# displayed one. Only nearby solid barriers can intersect that sweep.
		if b.body.collision_layer!=0 and absf(b.station-distance)<24.:
			b.body.force_update_transform()
	var colors := course.colors(distance)
	asphalt.set_shader_parameter("station",distance-course.anchor*Track.STEP)
	skylight.set_shader_parameter("station",distance-course.anchor*Track.STEP)
	asphalt.set_shader_parameter("palette",colors)
	asphalt.set_shader_parameter("tunnel",course.light(distance))
	props.paint.set_shader_parameter("palette",colors)
	props.paint.set_shader_parameter("clock",elapsed)
	var front := nearest(distance)
	asphalt.set_shader_parameter("gate",Vector3(front.center,distance-front.station,front.half) if front else Vector3(0,-500,0))
	asphalt.set_shader_parameter("pilot",Vector2(lateral,altitude))
	asphalt.set_shader_parameter("travel",fmod(distance,250.))
	asphalt.set_shader_parameter("power",power)
	warning.set_shader_parameter("blink",sin(elapsed*12.0))
