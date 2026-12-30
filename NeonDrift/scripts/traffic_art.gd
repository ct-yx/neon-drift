extends RefCounted
const Track = preload("res://scripts/track.gd")
const Geo = preload("res://scripts/geometry.gd")
const BLACK := Color("100c26")
const PLATE := Color("473765")
const STEEL := Color("8f91c4")
const WHITE := Color("def2ff")
const RED := Color("ff125a")
const GOLD := Color("ff9310")
const CYAN := Color("06ebff")
const BLUE := Color("405aff")
const MINT := Color("05ff94")
const RADIUS := .48
const Fleet = preload("res://scripts/interceptor.gd")
# Same order as Story.DRIVERS. The original racer remains the airshow fuselage.
const GRID := [
	preload("res://assets/fleet/meridian.res"),
	preload("res://assets/fleet/volt.res"),
	preload("res://assets/fleet/kestrel.res"),
	preload("res://assets/fleet/swift.res"),
	preload("res://assets/fleet/vesper.res"),
]
var fleet := Fleet.finish()
var liveries: Dictionary[Color,ShaderMaterial] = {}
var compatibility := RenderingServer.get_current_rendering_method()=="gl_compatibility"
var enamel := Geo.paint(preload("res://shaders/paint.gdshader"))
var beam := Geo.paint(preload("res://shaders/beam.gdshader"))
var field := Geo.paint(preload("res://shaders/field.gdshader"))
var designs := {}
var arm: CylinderMesh
var carriage: ArrayMesh
var indicators: ArrayMesh
var alarm: ArrayMesh
var membrane: ArrayMesh

func _init() -> void:
	enamel.set_shader_parameter("throttle",.62)
	fleet.set_shader_parameter("throttle",.62)
	fleet.set_shader_parameter("markings",preload("res://assets/fleet/grid_marks.png"))
	for design in [&"hauler",&"racer",&"patrol"]:
		designs[design]=Fleet.build(fleet,design)
	for shell in GRID:
		shell.surface_set_material(0,fleet)
	_turn_signals()
	designs[&"laser"] = _laser()
	designs[&"gate"] = _gate()
	designs[&"cell"] = _cell()
	designs[&"repair"] = _repair()

func paint_livery(node: MeshInstance3D, color: Color) -> void:
	if not compatibility:
		node.set_instance_shader_parameter("livery",color)
		return
	if not liveries.has(color):
		var finish: ShaderMaterial = fleet.duplicate()
		finish.set_shader_parameter("livery",color)
		liveries[color] = finish
	node.material_override = liveries[color]

# Tapered twin jets on the same engine sockets as the formation flyby.
func contrail(color:Color) -> Mesh:
	var glow:=Geo.paint(preload("res://shaders/stage_light.gdshader"))
	glow.set_shader_parameter("level",.68)
	var shape:=Geo.new()
	for side:float in [-1.,1.]:
		for j in 16:
			var t:=j/16.
			var a:=Vector3(side*(.595+t*.26),-.05,.9*j)
			var b:=a+Vector3(side*.01625,0.,.9)
			var tint:=color.lerp(Color.WHITE,.63*exp(-t*13.))*(1.-t*.74)
			shape.beam(a,b,.35*(1.-t),tint)
	return shape.mesh(glow)

func _ring(m: Geo, p: Vector3, r: float, w: float, c: Color, count := 8, kind := 1) -> void:
	for i in count:
		var a := TAU*i/count
		var b := TAU*(i+1)/count
		m.beam(p+Vector3(sin(a),cos(a),0)*r,p+Vector3(sin(b),cos(b),0)*r,w,c,kind)

# One folded launching surface, from the deck to the roof of the hauler.
const RAMP_FOOT := 10.
const RAMP_LIP := 3.1
const RAMP_TOP := 2.76
const HAULER_Y := 1.39
var launch_surface:=Geo.paint(preload("res://shaders/launch_surface.gdshader"))

func launch_ramp() -> ArrayMesh:
	launch_surface.set_shader_parameter("alloy",preload("res://assets/fleet/binder.png"))
	var ramp:=Geo.new()
	var a:=Vector3(0.,RAMP_TOP-HAULER_Y,RAMP_LIP)
	var b:=Vector3(0.,.09-HAULER_Y,RAMP_FOOT)
	var normal:=Vector3.RIGHT.cross(a-b).normalized()
	# Recess the tread between two rolled, bevelled rails.
	var profile:=[Vector2(0.,0.),Vector2(1.39,0.),Vector2(1.46,.069),
		Vector2(1.68,.069),Vector2(1.76,.004),Vector2(1.76,-.12),
		Vector2(1.62,-.21),Vector2(0.,-.21)]
	for side in [-1.,1.]:
		for j in range(1,profile.size()):
			var p:Vector3=Vector3.RIGHT*side*profile[j-1].x+normal*profile[j-1].y
			var q:Vector3=Vector3.RIGHT*side*profile[j].x+normal*profile[j].y
			var face:=Color.WHITE if j==1 else Color(.4,.4,.4)
			ramp.quad(a+p,a+q,b+q,b+p,face)
			if j>1:
				ramp.triangle(a,a+p,a+q,STEEL)
				ramp.triangle(b,b+p,b+q,STEEL)
	return ramp.mesh(launch_surface)

func _turn_signals() -> void:
	var blinker := Geo.new()
	for i in 3:
		var p := Vector3(.51+.364*i,.559,2.19)
		for sign_y in [-1.,1.]:
			blinker.beam(p,p+Vector3(-.22,sign_y*.215,0),.105,GOLD,2)
	indicators = blinker.mesh(enamel)

func _cell() -> ArrayMesh:
	var m := Geo.new()
	for i in 8:
		var a := Vector3.RIGHT.rotated(Vector3.UP,i*PI/4.)
		var b := Vector3.RIGHT.rotated(Vector3.UP,(i+1)*PI/4.)
		var c := (a+b).normalized()
		for sign_y:float in [-1.,1.]:
			var y:=Vector3.UP*sign_y
			var u:=a*.535+y*.063
			var v:=b*.535+y*.063
			var p:=c*.409+y*.29
			var q:=a.rotated(Vector3.UP,-PI/8.)*.409+y*.29
			m.triangle(u,v,p,CYAN)
			m.triangle(q,u,p,BLUE)
			m.triangle(q,p,y*.785,CYAN if i%2 else BLUE)
			var rim_a:=a*.56+y*.03
			var rim_b:=b*.56+y*.03
			var shoulder_a:=a*.559+y*.049
			var shoulder_b:=b*.559+y*.049
			m.quad(a*.55,b*.55,rim_b,rim_a,CYAN,2)
			m.quad(rim_a,rim_b,shoulder_b,shoulder_a,PLATE,1)
			m.quad(shoulder_a,shoulder_b,v,u,STEEL,1)
	return m.mesh(Geo.paint(preload("res://shaders/crystal.gdshader")))

func _repair() -> ArrayMesh:
	var m := Geo.new()
	_ring(m,Vector3.FORWARD*.09,.91,.18,STEEL,6,0)
	_ring(m,Vector3.BACK*.04,.687,.043,PLATE,36,0)
	_ring(m,Vector3.ZERO,.97,.13,RED,6,2)
	_ring(m,Vector3.ZERO,.81,.077,WHITE,6)
	for i in 6:
		var a := TAU*i/6.
		var b := TAU*(i+1)/6.
		var hub := Vector3(sin(a),cos(a),0)*.88
		m.casing(hub,Vector3(.245,.32,.24),PLATE,Basis(Vector3.BACK,-a))
		m.box(hub+Vector3.BACK*.13,Vector3(.11,.11,.04),WHITE,1)
		m.triangle(Vector3.ZERO,Vector3(sin(a),cos(a),0)*.8,Vector3(sin(b),cos(b),0)*.8,BLACK)
	for i in 2:
		m.box(Vector3.ZERO,Vector3(.29,1.08,.24),RED,2,Basis(Vector3.BACK,i*PI*.5))
		m.box(Vector3(0,0,.14),Vector3(.152,.91,.02),WHITE,1,Basis(Vector3.BACK,i*PI*.5))
	return m.mesh(enamel)

func _gate() -> ArrayMesh:
	var m := Geo.new()
	var plane := Geo.new()
	plane.quad(Vector3(.1-Track.HALF,.04,0),Vector3(Track.HALF-.1,.04,0),Vector3(Track.HALF-.1,5.1,0),Vector3(.1-Track.HALF,5.1,0),MINT)
	membrane = plane.mesh(field)
	for side: float in [-1.,1.]:
		for j in 4:
			var hub := Vector3(side*(Track.HALF+.35),.55+j*1.15,0)
			m.casing(hub,Vector3(.81,.69,2.36),PLATE)
			m.box(hub+Vector3.BACK*1.19,Vector3(.55,.088,.07),MINT,1)
		for z in [-1.,.0,1.]:
			var a := Vector3(side*(Track.HALF+.35),0.,z)
			var b := Vector3(side*(Track.HALF+.35),4.35,z)
			var c := Vector3(side*(Track.HALF-2.62),6.2,z)
			m.beam(a,b,.22,MINT,2)
			m.beam(b,c,.22,MINT,2)
			m.beam(c,Vector3(0,6.2,z),.22,MINT,2)
		if side>0: m.casing(Vector3(0,6.19,-.022),Vector3(9.6,1.52,1.98),BLACK)
		for j in 4:
			var tip := Vector3(side*(.84+j*.98),6.2,1.156)
			for y in [-1.,1.]:
				m.beam(tip,tip+Vector3(.51*side,.54*y,0),.15,MINT,2)
		for k in 5:
			for z in range(-2,3):
				var tip := Vector3((k-2)*4.2,.057,z*1.66)
				m.beam(tip,tip+Vector3(side*1.4,0,1.02),.14,MINT)
	return m.mesh(enamel)

func _laser() -> ArrayMesh:
	var m := Geo.new()
	var bulbs := Geo.new()
	for side: float in [-1.,1.]:
		var x := side*(Track.HALF+.43)
		m.casing(Vector3(x,3.56,0),Vector3(.76,7.85,1.07),BLACK)
		m.box(Vector3(x,3.54,.56),Vector3(.18,7.84,.12),GOLD,1)
		m.beam(Vector3(x,4.28,0),Vector3(side*(Track.HALF-2.),7.45,0),.48,STEEL,0)
		for y in [.49,6.91]:
			var hub := Vector3(x,y,.63)
			m.casing(hub,Vector3(1.19,1.03,.38),PLATE)
			_ring(m,hub+Vector3.BACK*.23,.337,.091,STEEL,16,0)
			_ring(m,hub+Vector3.BACK*.24,.226,.055,RED,12,1)
		for j in 7:
			bulbs.box(Vector3(side*(1.57+j*1.36),7.33,.787),Vector3(.86,.31,.12),GOLD,2)
			bulbs.box(Vector3(x,1.1+j*.825,.66),Vector3(.61,.24,.11),RED,2)
		m.beam(Vector3(0,8.55,.84),Vector3(side*1.23,6.47,.84),.138,GOLD,2)
	m.box(Vector3(0,7.26,0),Vector3(2.*Track.HALF+1.51,.84,1.39),PLATE)
	m.box(Vector3(0,6.81,0),Vector3(2.*Track.HALF+.25,.155,.99),RED,2)
	m.box(Vector3(0,7.34,.736),Vector3(2.66,2.44,.15),BLACK)
	m.beam(Vector3(-1.23,6.47,.84),Vector3(1.23,6.47,.84),.14,GOLD,2)
	m.box(Vector3(0,7.49,.88),Vector3(.158,.68,.12),WHITE,1)
	m.box(Vector3(0,6.901,.88),Vector3(.158,.161,.12),WHITE,1)
	m.box(Vector3(0,.03,0),Vector3(2.*Track.HALF-.05,.047,.132),GOLD,1)
	alarm = bulbs.mesh(enamel)
	var shoe := Geo.new()
	for y in [.096,6.46]:
		shoe.casing(Vector3(0,y,0),Vector3(1.38,.32,1.11),BLACK)
		shoe.box(Vector3(0,y,.58),Vector3(1.23,.19,.07),RED,2)
	for i in 3:
		var p := Vector3(0,5.55+i*.22,0)
		shoe.beam(p-Vector3(.45,-.23,0),p,.085,GOLD,2)
		shoe.beam(p+Vector3(.45,.23,0),p,.085,GOLD,2)
	carriage = shoe.mesh(enamel)
	arm = CylinderMesh.new()
	arm.height = 6.47
	arm.top_radius = RADIUS
	arm.bottom_radius = RADIUS
	arm.radial_segments = 64
	arm.material = beam
	return m.mesh(enamel)
