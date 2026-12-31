extends Node3D
## An encounter reserves its entire lateral footprint, including turn intent.
## An anchor is the player's station at closest approach, not a timer.
const Book = preload("res://scripts/story.gd")
var act := -1
var origin := 0.
var next_gate := 0
var next_repair := 0
const Track = preload("res://scripts/track.gd")
const Geo = preload("res://scripts/geometry.gd")
const Art = preload("res://scripts/traffic_art.gd")
const Arcade = preload("res://scripts/arcade.gd")
const BODY_X := 1.23
const BODY_S := 1.96
const NEAR := 1.18
const STAGE := 520.
const PREVIEW := 455.
const PORTALS := {3:-4.2,9:4.2,12:-4.2,16:4.2}
const OPEN_HALF := 4.4
const FAST_ENTRY := 168.
var express := -1
const WARNING := 1.6
const SWEEP := Track.HALF-1.3
const TRAVEL := 9.2
const POPULATION := 6
const COLORS := [Color("47c6ff"),Color("b776ff"),Color("ffad40"),Color("39ffd0"),Color("ff658b")]
const FIELD := 5
# Indexed by the same grid as Book.DRIVERS and COLORS. Speeds are m/s.
const CRUISE := [125.,122.,121.,121.,112.]
const SPORT_CRUISE := [157.,155.,161.,151.,143.]
const EXPERT_CRUISE := [224.,218.,229.,212.,202.]
const STEER_RATE := [8.5,11.,15.]
const CHARGE_SCALE := [1.,.78,.52]
const GATE_BONUS := [0.,37.,106.]
const BOOST_BONUS := [0.,36.,111.]
const LAUNCH := [84.,77.,101.,90.,72.]
const BRAKE_IN_TURN := [18.,9.,24.,11.,16.]
const NITRO := [181.,193.,197.,184.,170.]
const RECHARGE := [7.8,7.2,6.5,8.3,10.5]
const GRID_X := [-5.8,5.8,-3.2,3.8,-7.]
# How hard each pilot hunts the player down from behind, how often they
# commit to a light strip, and how readily they close the door on a pass.
const CATCH := [1.03,.99,1.05,1.,.95]
const STRIP_TAKE := [.85,.7,.95,.8,.6]
const STRIP_PACE := [.94,.95,.97,.93,.9]
const AGGRESSION := [.75,.55,.95,.65,.45]
const CATCH_CAP := 312.
const WAKE_MIN := 8.
const WAKE_RANGE := 105.
# Catch when the inner engine pod rides on the bevel. The nose can miss
# slightly without the side of the truck clipping the wider rear pods.
const RAMP_CATCH := 2.45
const OPTIONS := [&"wall",&"hauler",&"patrol",&"wall",&"laser"]
const OPENING := [&"hauler",&"patrol",&"wall",&"hauler",&"laser"]
const MARKS := [268.,835.,1660.,2180.,2860.]

class Actor:
	var root := Node3D.new()
	var shell: MeshInstance3D
	var lamp: MeshInstance3D
	var alarm: MeshInstance3D
	var slider: MeshInstance3D
	var beam: MeshInstance3D
	var kind: StringName
	var wall
	var serial := -1
	var anchor := 0.
	var s := 0.
	var x := 0.
	var old_x := 0.
	var old_s := 0.
	var half := 0.
	var depth := 0.
	var ratio := 0.
	var active := false
	var live := false
	var touched := false
	var resolved := false
	var minimum := INF
	var graze_side := 0.
	var graze_shift := false
	var left := 0.
	var right := 0.
	var turn_time := -1.
	var from_x := 0.
	var to_x := 0.
	var alarm_time := -1.
	var sweep_time := -1.
	var sweep_rate := 9.2
	var direction := 1.
	var lead := 0.
	var line := 0.
	var pace := 0.
	var recovery := 0.
	var finish_time := INF
	var boost_left := 0.
	var recharge := 0.
	var gate_left := 0.
	var grid := -1
	var exit_side:=0.
	var trail:MeshInstance3D
	var livery:=Color.TRANSPARENT
	var deck := 0.
	var air := 0.
	var ramp: MeshInstance3D
	var low: MeshInstance3D
	var hot := true
	var portal := false
	var express_ramp := false
	var ramp_truck := false
	var launched := false
	var yielding := false
	var shove_speed := 0.
	var strip_side := 0.
	var focus := 0.
	var flow_left := 0.
	var strip_left := 0.
	var block_x := 0.
	var block_left := 0.
	var block_wait := 0.
	var plan_left := 0.
	var plan_x := 0.
	var traffic_cap := INF

class Item:
	var mesh: MeshInstance3D
	var active := false
	var kind: StringName
	var s := 0.
	var x := 0.
	var veil: MeshInstance3D

var actors: Array[Actor] = []
var items: Array[Item] = []
var racer: Actor
var art := Art.new()
var rng := RandomNumberGenerator.new()
var bus: Arcade
var course: Track
var road
var last := 0.
var next_id := 0
var prev_s := 0.
var prev_x := 0.
var next_fan_cell:=0
var passed := 0
var queued := 0
var pool_peak := 0
var pilot
var beat := 0.
var rank := 4
var rivals: Array[Actor] = []
var drafting := false
var guide_side := 2 # -1/0/1: selected courier, 2: none
var events
var visitors:Array[Actor]=[]
var joined:=0
var borrowed:=false
var following_guide := false
var draft_source:Actor
var stream:MeshInstance3D
var airflow:=Geo.paint(preload("res://shaders/slipstream.gdshader"))
var edges:=PackedVector4Array()

func _build_stream() -> void:
	edges.resize(50)
	var g:=Geo.new()
	for side in [-1.,1.]:
		for i in 24:
			var a:=Vector3(side,0.,i)
			var b:=a+Vector3.UP
			var c:=b+Vector3.BACK
			var d:=a+Vector3.BACK
			var u:=Vector2(0.,i/24.)
			var v:=u+Vector2.DOWN/24.
			g.triangle(a,b,c,Color.WHITE,0,u,u+Vector2.RIGHT,v+Vector2.RIGHT)
			g.triangle(a,c,d,Color.WHITE,0,u,v+Vector2.RIGHT,v)
	stream=Geo.place(self,"Slipstream",g.mesh(airflow))
	stream.custom_aabb=AABB(Vector3(-250,-250,-250),Vector3.ONE*500.)
	stream.hide()

# A truck or the river escort can give a real tow without being a racer
# ahead of us. Only recommend following a rival the pilot can still catch.
func can_suggest_draft(s:float,speed:float,following:=false) -> bool:
	if rank<=1 or bus.energy>=90.: return false
	for e in rivals:
		if following and e!=draft_source: continue
		if not e.active or not e.live or not e.root.visible or e.resolved or e.recovery>0. or e.finish_time!=INF: continue
		var gap:=e.s-s
		if gap<=WAKE_MIN or gap>=WAKE_RANGE: continue
		if course.branch(s,pilot.lateral)!=course.branch(e.s,e.x): continue
		if absf(pilot.deck-e.deck)>1.5 or absf(pilot.deck+pilot.air-e.deck-e.air)>=1.: continue
		# At the current closing rate, don't recommend a car we'll pass
		# during the call, or one already pulling out of reach.
		var relative:=e.pace/course.metric(e.s,e.x)-speed/course.metric(s,pilot.lateral)
		if gap+relative*2.>WAKE_MIN and gap+relative<WAKE_RANGE: return true
	return false

func _show_stream(s:float,time:float) -> void:
	var e:=draft_source
	stream.visible=e!=null and e.live and e.active
	if not stream.visible: return
	if express==3 and s>=Track.Night.START and e.grid==road.get_parent().night.relay_lead():
		# The relay's two engine trails already cover this wake.
		stream.hide()
		return
	var rear:=e.s-e.depth
	var reach:=rear-s-1.
	for i in 25:
		var t:=i/24.
		var station:=rear-t*reach
		var frame:=course.frame(station,e.x)
		var h:float=road.elevation(station-road.HIGH) if act==1 and e.grid==0 else 0.
		var center:=frame.origin+frame.basis.y*(h+.85+(.28+e.air)*(1.-t))
		for j in 2:
			var side:=j*2.-1.
			var span:=lerpf(e.half*.72,2.25,1.-exp(-t*reach*.15))
			var pos:=center+frame.basis.x*side*span
			edges[2*i+j]=Vector4(pos.x,pos.y,pos.z,side)
	airflow.set_shader_parameter("edges",edges)
	airflow.set_shader_parameter("reach",reach)
	airflow.set_shader_parameter("clock",time)

var race_clock := 0.
var player_finish := INF
var route := Track.new()
var race_gates:Array[float]=[]
var race_packs:Array=[]
var race_strips:Array=[]
var difficulty := 1
var player_pace := 0.
var player_speed := 0.
var blocks := 0
var projection := Vector4.ZERO
const Breakup = preload("res://scripts/breakup.gd")
var wrecks:Array[Breakup]=[]
var next_wreck:=0

func _strip(width:float, length:float, color:Color) -> Mesh:
	var g := Geo.new()
	g.box(Vector3.ZERO,Vector3(width,.12,length),color,2)
	return g.mesh(art.enamel)

# Mirror one asymmetric arch. The dark fourth beat shuts off both side bars.
func _portal() -> Mesh:
	var g:=Geo.new()
	var middle:=Track.WIDTH
	for side:float in [-1.,1.]:
		var edge:=middle+side*OPEN_HALF
		var width:=Track.HALF-side*edge
		var center:=Vector3(edge+side*width*.5,1.,0.)
		for h in [-.58,0.,.58]:
			g.box(center+Vector3.UP*h,Vector3(width,.12,.22),Color("ff123c"),2)
		g.casing(Vector3(edge,1.52,0.),Vector3(.24,3.06,.38),Color("483752"))
		g.box(Vector3(edge-side*.18,1.53,.15),Vector3(.1,2.97,.2),Color("20ffbe"),2)
		g.beam(Vector3(middle,2.58,.24),Vector3(middle+side*.83,3.2,.24),.16,Color("67ffd4"),2)
	g.box(Vector3(middle,3.39,0.),Vector3(OPEN_HALF*2.,.18,.36),Color("22ffd2"),2)
	return g.mesh(art.enamel)

func _ready() -> void:
	_build_stream()
	road = get_parent()
	course = road.course
	pilot = road.get_parent().get_node("Pilot")
	for i in 4:
		var pieces:=Breakup.new()
		add_child(pieces)
		pieces.setup(art)
		wrecks.append(pieces)
	var sweep := _portal()
	var ramp := art.launch_ramp()
	for i in POPULATION+FIELD:
		var e := Actor.new()
		e.wall = road.barriers[i]
		e.root.name = "Traffic%02d" % i
		add_child(e.root)
		e.shell = Geo.place(e.root,"Body",art.designs[&"hauler"])
		e.shell.lod_bias = 2.5
		e.lamp = Geo.place(e.root,"TurnSignal",art.indicators)
		e.alarm = Geo.place(e.root,"Alarm",art.alarm)
		e.slider = Geo.place(e.root,"Emitter",art.carriage)
		e.beam = Geo.place(e.slider,"Column",art.arm)
		e.ramp = Geo.place(e.root,"LaunchRamp",ramp)
		e.low = Geo.place(e.root,"ClearanceGate",sweep)
		e.beam.position.y = art.arm.height*.5
		actors.append(e)
	for i in FIELD:
		var entry := actors[POPULATION+i]
		entry.grid = i
		entry.livery=COLORS[i]
		art.paint_livery(entry.shell,entry.livery)
		entry.trail=Geo.place(entry.shell,"Parallax",art.contrail(entry.livery))
		entry.trail.position.z=2.05
		entry.trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		entry.trail.hide()
		rivals.append(entry)
	racer = rivals[0]
	# A second field can merge without consuming a scoring slot or a
	# collision wall. Reuse the same wing sweep, draft, ram and scoring.
	for i in 12:
		var guest:=Actor.new()
		guest.kind=&"racer"
		guest.serial=300+i
		guest.depth=2.35
		guest.half=1.03
		var trim:=(i*3)%FIELD
		guest.livery=COLORS[trim]
		add_child(guest.root)
		guest.shell=Geo.place(guest.root,"Relay",Art.GRID[trim])
		art.paint_livery(guest.shell,guest.livery)
		guest.trail=Geo.place(guest.shell,"Ribbon",art.contrail(guest.livery))
		guest.trail.position.z=2.05
		guest.root.hide()
		visitors.append(guest)
	for i in 60:
		var item := Item.new()
		item.mesh = Geo.place(self,"Pickup%02d" % i,art.designs[&"cell"])
		if i<4:
			item.veil = Geo.place(item.mesh,"Membrane",art.membrane)
		items.append(item)

func reset(state: Arcade, seed_value: int, chapter := -1, from_station:=0.) -> void:
	close_relay()
	joined=0
	borrowed=false
	guide_side = 2
	following_guide = false
	stream.hide()
	for pieces in wrecks: pieces.hide()
	next_wreck=0
	draft_source = null
	drafting = false
	act = chapter
	express = course.link
	origin = maxi(act,0)*Book.LENGTH
	bus = state
	rng.seed = Book.SEEDS[act] if act>=0 else seed_value
	for e in actors:
		_retire(e)
	for item in items:
		item.active = false
		item.mesh.visible = false
	prev_s = 0.
	prev_x = 0.
	next_id = 0
	passed = 0
	queued = 0
	pool_peak = 0
	last = 0.
	projection = Vector4.ZERO
	race_clock = 0.
	next_fan_cell=0
	player_finish=INF
	route.story=act>=0
	route.set_city(act)
	route.link=express
	route.seed_value=course.seed_value
	route.generated=-1
	# The visible event queue discards passed sectors. Keep the same
	# open gates and passing zones for all six entrants on a story stage.
	race_gates.clear()
	race_packs.clear()
	race_strips.clear()
	player_pace=0.
	player_speed=0.
	blocks=0
	if express>=0 or (act>=0 and act<Book.BOOSTS.size()):
		for mark in (Book.LINK_BOOSTS[express] if express>=0 else Book.BOOSTS[act]):
			var station:float=origin+mark
			if not events or (not events.protected_at(station) and not events.overlaps_strip(station,station)):
				race_gates.append(station)
		if events:
			for event in events.schedule:
				if event.kind==events.PACK: race_packs.append(event)
				if event.kind in [events.TIDE,events.BRIDGE,events.TITAN]: race_strips.append(event)
	rank = 4
	for e in rivals:
		e.finish_time=INF
		e.recovery=0.
		e.gate_left=0.
		e.boost_left=0.
		e.recharge=float([4.3,6.2,1.85,3.2,7.7][e.grid])
		e.focus=0.
		e.flow_left=0.
		e.strip_left=0.
		e.block_left=0.
		e.block_wait=0.
		e.plan_left=0.
		e.plan_x=GRID_X[e.grid]
		e.traffic_cap=INF
	var start:=maxf(from_station,origin+(Book.START if act==0 else 0.))
	if act!=4:
		for e in rivals:
			var i := e.grid
			_place(e,&"racer",start+float([22.,15.,8.,-6.,-13.][i]),GRID_X[i],false,-i-1)
			e.pace = 420./3.6
			e.live = true
	if act>=0 or express>=0:
		last = start
		prev_s = last
		next_gate = 0
		next_repair = 0
		if act==4: return
		if from_station>0.:
			var cues:Array=Book.LINK_BOOK[express] if express>=0 else Book.BOOK[act]
			var repairs:Array=Book.LINK_REPAIRS[express] if express>=0 else Book.REPAIRS[act]
			while next_id<cues.size() and origin+cues[next_id][0]<start: next_id+=1
			while next_gate<race_gates.size() and race_gates[next_gate]<start: next_gate+=1
			while next_repair<repairs.size() and origin+repairs[next_repair]<start: next_repair+=1
		if act==0 and from_station<=Book.START:
			_string(Book.FIRST_CELLS,0.,7,20.)
		else:
			_string(last+54.,0.,8,12.)
		_plan(last,57.)
		_update_visuals(prev_s,0.)
		return
	_string(32.,0.,9,11.)
	_string(551.,0.,8,15.)
	_pickup(&"gate",1198.,0.)
	_pickup(&"repair",1745.,0.)
	_plan(0.,42.)
	_update_visuals(0.,0.)

func standing_start() -> void:
	for e in rivals: e.pace=0.

func _retire(e: Actor) -> void:
	e.active = false
	e.live = false
	e.root.visible = false
	if not e.wall: return
	e.wall.station = -INF
	e.wall.body.visible = false
	e.wall.body.collision_layer = 0

func _pickup(kind: StringName, s: float, x: float) -> void:
	if events and events.overlaps_strip(s,s): return
	for i in range(0 if kind==&"gate" else 4,4 if kind==&"gate" else items.size()):
		var p := items[i]
		if p.active:
			continue
		p.active = true
		p.kind = kind
		p.mesh.mesh = art.designs[kind]
		p.mesh.visible = false
		p.s = s
		p.x = x
		bus.event.emit(&"spawn",kind,s,p.x,0.)
		return
	push_error("Pickup pool capacity exceeded")

func _string(start: float, x: float, count: int, step: float) -> void:
	for i in count:
		_pickup(&"cell",start+step*i,x)

func _place(e: Actor, kind: StringName, s: float, x: float, wide: bool, serial: int, ramp:=false) -> void:
	e.launched = false
	e.yielding = false
	e.shove_speed = 0.
	e.strip_side = 0.
	e.exit_side=0.
	e.deck = 0.
	e.air = 0.
	e.express_ramp=false
	e.portal=false
	e.ramp_truck = kind==&"hauler" and (ramp or (act<0 and express<0 and serial%3==0))
	e.ramp.visible = e.ramp_truck
	e.low.visible = false
	e.hot = true
	e.kind = kind
	e.active = true
	e.live = false
	e.resolved = false
	e.touched = false
	e.root.visible = false
	e.lamp.visible = false
	e.lamp.transparency = 0.
	e.alarm.visible = false
	e.slider.visible = kind==&"laser"
	e.shell.visible = kind!=&"wall"
	e.shell.transparency = 0.
	e.ramp.transparency = 0.
	e.shell.transform = Transform3D.IDENTITY
	e.serial = serial
	e.anchor = s
	e.s = s
	e.x = x
	e.from_x = x
	e.to_x = x
	e.minimum = INF
	e.graze_side = 0.
	e.graze_shift = false
	e.ratio = 0.
	e.turn_time = -1.
	e.alarm_time = -1.
	e.sweep_time = -1.
	e.sweep_rate = TRAVEL
	e.direction = -1. if act==2 and serial%2==1 else 1.
	e.line = 0.
	if kind!=&"wall":
		e.shell.mesh = Art.GRID[e.grid] if kind==&"racer" and e.grid>=0 else art.designs[kind]
	match kind:
		&"wall":
			road.place_wall(e.wall,s,x,int(wide)+rng.randi_range(0,1)*2,rng.randf_range(-.075,.075))
			e.half = e.wall.half
			e.depth = .8
		&"hauler":
			e.half = 1.74
			e.depth = 3.4
			e.ratio = .295
		&"patrol":
			e.half = 1.33
			e.depth = 2.34
			e.ratio = .48
			e.to_x = x-signf(x)*Track.WIDTH
		&"laser":
			e.x = -SWEEP*e.direction
			e.half = Art.RADIUS
			e.depth = Art.RADIUS
		&"racer":
			e.half = 1.03
			e.depth = 2.35
	e.left = minf(e.x,e.to_x)-e.half
	e.right = maxf(e.x,e.to_x)+e.half
	e.old_s = e.s
	e.old_x = e.x
	bus.event.emit(&"spawn",kind,s,e.x,serial)

func _free() -> Actor:
	for e in actors:
		if e.grid<0 and not e.active:
			return e
	return null

func _score(s: float, speed: float) -> void:
	# Schedule in absolute track metres. Sight corrections use the fixed
	# ribbon only, independent of throttle, hits, or the timing of a retry.
	var cues: Array = Book.LINK_BOOK[express] if express>=0 else Book.BOOK[act]
	var repairs: Array = Book.LINK_REPAIRS[express] if express>=0 else Book.REPAIRS[act]
	if act==0 and s>7140.:
		# Two trails diverge on the plaza. Only the cool trail continues
		# on the lower deck. Keep the centre free for late arrivals.
		while next_fan_cell<54:
			var mark:=7570.+next_fan_cell*30. if next_fan_cell<18 else 8150.+(next_fan_cell-18)*24.
			if mark>s+355.: break
			# A late chapter preview can start beyond the entire split.
			if mark<s:
				next_fan_cell+=1
				continue
			var line:=Track.WING*smoothstep(7500.,8010.,mark)
			if next_fan_cell==0: line=0.
			elif next_fan_cell<18: _pickup(&"cell",mark,-line)
			if absf(mark-Book.FORK_REPAIR)>28.: _pickup(&"cell",mark,line)
			next_fan_cell+=1
	if act==3 and s>37900.:
		# Draw both lines before the choice. The centre of each inverted
		# deck remains legible even at 90 degrees and at maximum boost.
		# Longer outer streets cover about 2 m per station. Tighten the
		# spacing inside the split, keeping the original entry markers.
		while next_fan_cell<60:
			var at:=38300.+next_fan_cell*30. if next_fan_cell<8 else 38540.+(next_fan_cell-8)*17.5
			if at>s+320.: break
			var line:=Track.WING*smoothstep(38230.,38545.,at)
			for side:float in [-1.,1.]:
				if at>=s and (at>38540. or line>8.):
					_pickup(&"cell",at,side*line)
			next_fan_cell+=1
	while next_gate<race_gates.size() and race_gates[next_gate]-s<500.:
		var at:=race_gates[next_gate]
		_pickup(&"gate",at,-Track.WING if course.split(at) else 0.)
		next_gate += 1
	while next_repair<repairs.size() and repairs[next_repair]+origin-s<460.:
		var at:float=origin+repairs[next_repair]
		_pickup(&"repair",at,Track.WING if act==0 and course.split(at) else 0.)
		next_repair += 1
	while next_id<cues.size() and origin+cues[next_id][0]-s<maxf(630.,speed*4.8):
		var cue: Array = cues[next_id]
		if events and events.protected_at(origin+cue[0]):
			next_id+=1
			continue
		var kind: StringName = {"G":&"laser","F":&"hauler","L":&"laser","H":&"hauler","R":&"hauler","B":&"wall","W":&"wall","P":&"patrol"}[cue[1]]
		var wide: bool = cue[1]=="W"
		var x := 0. if kind==&"laser" else Track.lane_x(cue[2])+(2.1 if wide else 0.)
		var at := maxf(origin+cue[0],last+245.)
		var tight := course.kind(at)==Track.TUNNEL or absf(course.curvature(at))>.0024 or absf(course.summit(at))<210.
		if tight: at = maxf(at,last+315.)
		if kind==&"laser": at = maxf(at,last+355.)
		# If several encounters were deferred by crests, their corrected
		# anchor may be beyond the live ribbon. Wait for the next rebase.
		var horizon:float=course.tail*Track.STEP
		while at<horizon and at<=origin+Book.FINISH-265. and (not course.visible_approach(at,x) or (kind==&"laser" and _at_portal(at))):
			at += 5.
		if at>=horizon: return
		if at>origin+Book.FINISH-265.: break
		# Check the corrected station. Leave room for a patrol's moving
		# approach (335 m at 48%) and for the tail of a passing vehicle.
		if events and (events.protected_at(at) or events.overlaps_strip(at-175.,at+24.)):
			next_id+=1
			continue
		var e := _free()
		if e==null: return
		_place(e,kind,at,x,wide,next_id,cue[1] in ["R","F"])
		e.express_ramp=cue[1]=="F"
		e.lead = PREVIEW if e.ratio<=0. else minf(335.,(at-last-39.)/e.ratio)
		if kind==&"laser":
			e.portal=cue[1]=="G" or (act==2 and next_id in PORTALS)
			if e.portal:
				e.x=Track.lane_x(cue[2]) if cue[1]=="G" else PORTALS[next_id]
				e.old_x=e.x
				e.low.scale.x=1. if e.x>=0. else -1.
				e.low.position.x=e.x-e.low.scale.x*Track.WIDTH
				e.slider.hide()
			else: e.sweep_rate = cue[2]
		e.line = e.x if e.portal else _route(e)
		if e.ramp_truck:
			_string(at-164.,e.x,7,15.)
		elif e.portal:
			_string(at-88.,e.x,5,16.)
		elif kind!=&"laser" and (next_id%3!=1 or act==0):
			_string(at-98.,e.line,6+next_id%3,10.)
		next_id += 1
		last = at
		queued += 1
		# One convoy reserves one corridor. Followers share its signal, lane
		# and approach. Leave the full reaction budget after its last truck.
		if e.express_ramp:
			for delta:float in [32.,65.,248.]:
				var truck:=_free()
				if not truck: break
				last=at+delta
				_place(truck,&"hauler",last,x,false,e.serial)
				truck.lead=e.lead+delta
				truck.line=e.line
				queued+=1
		elif act==1 and e.serial in [3,12]:
			for k in (3 if e.serial==3 else 2):
				var truck := _free()
				if not truck: break
				last += 27.
				_place(truck,&"hauler",last,x,false,e.serial)
				truck.line = e.line
				truck.lead = e.lead+27.*(k+1)
				queued += 1

func _plan(s: float, speed: float) -> void:
	if act>=0 or express>=0:
		_score(s,speed)
		return
	# Even immediate boost can't close two consecutive windows in less
	# than 1.48 s. Budget and sight margins grow in low-visibility sections.
	while last-s < maxf(STAGE,speed*4.1):
		var e := _free()
		if not e:
			return
		var kind: StringName
		var at := 0.
		var x := 0.
		var wide := false
		if next_id<OPENING.size():
			kind = OPENING[next_id]
			at = MARKS[next_id]
			x = 8.4 if kind==&"patrol" else 0.
		else:
			var pressure := minf(1.,floorf(s/Track.SECTOR)*.085)
			var budget := lerpf(1.82,1.48,pressure)
			var spacing := maxf(Arcade.MAX_SPEED*budget,speed*(budget+.19))
			at = last+spacing+rng.randf_range(0.,39.)
			if Track.feature(at)==Track.TUNNEL or absf(course.curvature(at))>.0024 or absf(Track.crest_distance(at))<230.:
				at += 56.
			kind = OPTIONS[rng.randi_range(0,OPTIONS.size()-1)]
			if kind==&"laser" and (absf(course.curvature(at))>.0017 or absf(Track.crest_distance(at))<210.):
				kind = &"hauler"
			if kind==&"patrol":
				x = -8.4 if rng.randf()<.5 else 8.4
			elif kind!=&"laser":
				wide = kind==&"wall" and rng.randf()<(.29+pressure*.26)
				x = Track.lane_x(rng.randi_range(0,3 if wide else 4))+(2.1 if wide else 0.)
		# Even the onboarding sequence has to pass the sight test for the route seed.
		var horizon:float=course.tail*Track.STEP
		while at<horizon and ((events and events.reserved(at)) or not course.visible_approach(at,x) or (kind==&"laser" and _at_portal(at))):
			at += 10.
		if at>=horizon: return
		_place(e,kind,at,x,wide,next_id)
		e.lead = PREVIEW
		if e.ratio>0.:
			e.lead = minf((at-last-39.)/e.ratio,clampf(speed*2.4+110.,254.,410.))
		e.line = _route(e)
		if next_id>=OPENING.size():
			if next_id%7==0:
				_pickup(&"repair",at-108.,e.line)
			elif next_id%4==2 and not _at_portal(at+67.):
				_pickup(&"gate",at+67.,0.)
			if kind!=&"laser" and next_id%4!=3:
				_string(at-89.,e.line,rng.randi_range(5,8),10.)
		next_id += 1
		queued += 1
		last = at

func _at_portal(s: float) -> bool:
	return absf(fposmod(s-75.+150.,300.)-150.)<29. and course.kind(s)==Track.OPEN

func _route(e: Actor) -> float:
	# Reward strings stay in the inner three lanes. A Patrol reserves both
	# endpoints for its whole lifetime, including the one-second signal.
	if e.kind==&"patrol" or e.kind==&"laser":
		return 0.
	var edge := e.left if e.x>0. else e.right
	var line := edge+(-1. if e.x>0. else 1.)*(BODY_X+.65)
	if e.serial==0:
		line = -3.62
	if absf(line)>4.4:
		line = Track.lane_x(1 if e.x>=0. else 3)
	return line

func nearest(s: float) -> Actor:
	var first: Actor
	for e in actors:
		if e.active and e.kind!=&"racer" and not e.resolved and e.anchor>=s-15.:
			if not first or e.anchor<first.anchor:
				first = e
	return first

# Sample the preferred racing line and five alternatives at 8–12 Hz.
# A hazard stores lateral position, clearance, time to contact and speed.
func _plan_line(e:Actor,preferred:float,x:float,expert:bool) -> void:
	var horizon:=1.55 if expert else 1.12
	var steer:=float(STEER_RATE[difficulty])
	var hazards:Array[Vector4]=[]
	for car in actors:
		if car==e or not car.active or not car.live or absf(car.deck-e.deck)>1.5 or car.finish_time<INF: continue
		var dist:=car.s-e.s
		if dist< -8.: continue
		var pace:=car.pace if car.grid>=0 else car.ratio*player_speed
		var eta:=maxf(0.,dist-9.)/maxf(1.,e.pace-pace)
		if eta>horizon: continue
		var centre:=car.x
		if car.kind==&"laser":
			if car.portal:
				preferred=car.x
				continue
			if act==2:
				var phase:=beat+eta/.445
				if fposmod(phase,4.)>=3.: continue
				centre=car.direction*laser_x(phase,4.6)
			elif car.sweep_time>=0.:
				centre=car.direction*laser_x(car.sweep_time+eta,car.sweep_rate)
		elif car.kind==&"patrol" and car.turn_time>=0.:
			centre=lerpf(car.from_x,car.to_x,smoothstep(1.,2.21,car.turn_time+eta))
		hazards.append(Vector4(centre,car.half+e.half+.65,eta,pace))
	var distance:=prev_s-e.s
	if distance>=-8. and absf(e.deck-pilot.deck)<1.5:
		var eta:=maxf(0.,distance-10.)/maxf(1.,e.pace-player_speed)
		if eta<horizon: hazards.append(Vector4(x,BODY_X+e.half+.7,eta,player_speed))
	var best:=INF
	var line:=preferred
	e.traffic_cap=INF
	for j in 6:
		var lane:=preferred if j==0 else (j-3)*4.05
		var cost:=absf(lane-preferred)+.32*absf(lane-e.x)
		if not hazards.is_empty(): cost+=.68*absf(lane-e.plan_x)
		var cap:=INF
		for hazard in hazards:
			# Hold the chosen passing side unless a new obstacle forces an escape.
			if hazard.z<.8 and absf(e.plan_x-hazard.x)>=hazard.y and (lane-hazard.x)*(e.plan_x-hazard.x)<0.:
				cost+=20.
			var predicted:=move_toward(e.x,lane,steer*maxf(.12,hazard.z))
			var clearance:=absf(predicted-hazard.x)-hazard.y
			if clearance<0.:
				cost+=(38.-clearance*12.)/(.35+hazard.z)
				if hazard.z<.45: cap=minf(cap,maxf(86.,hazard.w))
			elif clearance<1.: cost+=3.*(1.-clearance)
		if cost<best:
			best=cost
			line=lane
			e.traffic_cap=cap
	e.plan_x=line
	e.plan_left=.08 if expert else .125

# Only the easy field adjusts its speed to the player.
func _rival_step(e:Actor,x:float,dt:float) -> void:
	var i:=e.grid
	var expert:=difficulty==2
	var gap:=e.s-prev_s
	var bend:=route.route_bend(e.s+maxf(38.,e.pace*.65))/Track.MAX_CURVATURE
	var load:=minf(1.,absf(bend))
	var specialist:bool=act>=0 and act<Book.CHALLENGERS.size() and i==Book.CHALLENGERS[act]
	var desired:=float(CRUISE[i])+maxi(0,act)*2.+(5. if specialist else 0.)-load*float(BRAKE_IN_TURN[i])
	if difficulty>0:
		# Independent race pace, with different cornering and launch strengths.
		var pace:=float(EXPERT_CRUISE[i] if expert else SPORT_CRUISE[i])
		desired=pace+(7. if specialist else 0.)-load*float(BRAKE_IN_TURN[i])*(.55 if expert else .85)
	if act==0: desired+=Track.Dusk.downhill(e.s)
	e.gate_left=maxf(0.,e.gate_left-dt)
	e.boost_left=maxf(0.,e.boost_left-dt)
	e.recharge=maxf(0.,e.recharge-dt)
	var ready:=e.recharge<=0. and e.gate_left<=0.
	if difficulty>0 and ready:
		var exit_load:=absf(route.route_bend(e.s+maxf(150.,e.pace*1.35)))/Track.MAX_CURVATURE
		var sprint:=(act>=0 or express>=0) and origin+Book.FINISH-e.s<640.
		ready=e.traffic_cap==INF and e.flow_left<=0. and e.strip_left<=0. and (sprint or exit_load<.46 or exit_load<load*.7)
	elif difficulty==0:
		ready=ready and (load<.26 or i==1 and load<.53)
	if ready:
		e.boost_left=(2.35 if specialist else 1.8)+(.7 if expert else 0.)
		e.recharge=float(RECHARGE[i])*CHARGE_SCALE[difficulty]+e.boost_left
	if e.gate_left>0.: desired=maxf(desired,Arcade.GATE_SPEED+GATE_BONUS[difficulty])
	if e.boost_left>0.:
		var boost:=float(NITRO[i])+float(BOOST_BONUS[difficulty])-load*28.
		desired=maxf(desired,boost) if difficulty>0 else boost
	var goal:=clampf(float(GRID_X[i])*.66+bend*4.6,-8.35,8.35)
	if events and act==3:
		if i==3:
			for pad in events.pads:
				if pad.x-e.s>224.: break
				if pad.x+pad.y>e.s:
					goal=pad.z
					break
		for pool in events.water:
			if pool.x-e.s>145.: break
			if e.s<pool.x+pool.y and absf(goal-pool.z)<pool.w: goal=0.
	if events and i>=2:
		for pack in (events.schedule if act<0 else race_packs):
			if pack.kind!=events.PACK: continue
			var d:float=e.s-pack.start
			var strength:=Track.window(d,-118.,68.,pack.length-130.,pack.length)
			if strength<=0.: continue
			desired+=strength*float([25.,33.,41.][i-2])
			goal=lerpf(goal,pack.side*float([-6.2,0.,6.2][i-2]),strength)
	e.flow_left=maxf(0.,e.flow_left-dt)
	e.strip_left=maxf(0.,e.strip_left-dt)
	e.block_left=maxf(0.,e.block_left-dt)
	e.block_wait=maxf(0.,e.block_wait-dt)
	# Light strips and FLOW work for the rivals the same way they do for the
	# player: ride the line for strip speed, fill focus to trigger FLOW.
	var strip:=_strip_line(e) if race_clock>1.35 else Vector2.INF
	if strip.is_finite() and absf(e.x-strip.x)<strip.y:
		e.strip_left=.3
		e.focus+=dt*16.
	if e.focus>=100.:
		e.focus=0.
		e.flow_left=6.
	if e.flow_left>0.: desired=maxf(desired,Arcade.FLOW_SPEED*(1. if expert else float(STRIP_PACE[i]))-load*(18. if difficulty>0 else 30.))
	if e.strip_left>0.:
		var power:=expert and (e.flow_left>0. or e.boost_left>0.)
		desired=maxf(desired,Arcade.STRIP_BOOST_SPEED if power else Arcade.STRIP_SPEED*(1. if expert else float(STRIP_PACE[i])))
	else: desired+=5.*sin(race_clock*(.21+.05*i)+i*1.7)
	if difficulty==0:
		desired+=clampf((_catch_up(e,gap,desired)-desired)*.2,-16.,6.)
	else:
		desired=minf(Arcade.STRIP_BOOST_SPEED,desired)
	# Leave the grid in lane, then choose a line through pickups and traffic.
	# Leave the practice cells for the player even after a late launch.
	var practice:=act==0 and e.s<Track.FAN
	if race_clock>1.35:
		var closest:=105.
		for p in items:
			if not practice and p.active and p.kind==&"cell" and p.s>e.s and p.s-e.s<closest and absf(p.x-e.x)<4.:
				goal=p.x
				closest=p.s-e.s
		if strip.is_finite(): goal=strip.x
		# Close the door on a player closing from behind: commit to one
		# line early enough to be read, then hold it. Never move across a
		# hull that is already alongside (see the overlap guard below).
		var closing:=player_speed-e.pace
		var lane_play:bool=absf(e.deck-pilot.deck)<1.5 and not (events and events.following) and bus.flow_left<=0.
		if e.block_left<=0. and e.block_wait<=0. and lane_play and gap>14. and gap<90. and closing>4. and closing<80.:
			var contact:=(gap-9.)/closing
			if contact>.5 and contact<1.6 and absf(x-e.x)<5.2 and _roll(e,floorf(race_clock/4.))<float(AGGRESSION[i]):
				e.block_x=clampf(x,-6.8,6.8)
				e.block_left=1.5
				e.block_wait=4.
				blocks+=1
		if e.block_left>0. and gap>9. and lane_play: goal=e.block_x
		if difficulty>0:
			e.plan_left-=dt
			if e.plan_left<=0.: _plan_line(e,goal,x,expert)
			goal=e.plan_x
			desired=minf(desired,e.traffic_cap)
		else:
			for obstacle in actors:
				if obstacle.grid>=0 or not obstacle.active or e.deck>1.: continue
				var ahead:=obstacle.s-e.s
				if ahead< -9. or ahead>maxf(88.,e.pace*.8): continue
				if obstacle.kind==&"laser":
					if obstacle.portal: goal=obstacle.x
					else:
						var beam:=obstacle.direction*laser_x(beat+maxf(ahead,0.)/maxf(1.,e.pace)/.445,4.6) if act==2 else obstacle.x
						goal=-5. if beam>0. else 5.
				elif absf(obstacle.x-goal)<obstacle.half+1.65:
					goal=_pass_lane(e.x,obstacle.x)
				if ahead>0. and ahead<38. and absf(e.x-obstacle.x)<obstacle.half+e.half and obstacle.kind!=&"laser":
					desired=minf(desired,84.)
			for other in rivals:
				if other==e or not other.active or absf(e.deck-other.deck)>2.: continue
				var ahead:=other.s-e.s
				if ahead>12. and ahead<75. and absf(e.x-other.x)<2.2:
					desired=maxf(desired,maxf(144.,other.pace+6.))
				if ahead> -7. and ahead<25. and absf(other.x-goal)<3.:
					goal=_pass_lane(e.x,other.x)
				# Rivals fight each other too: cover a faster car closing behind.
				elif ahead< -9. and ahead> -45. and other.pace>e.pace+3. and absf(other.x-e.x)<3.6:
					goal=lerpf(goal,other.x,.6*float(AGGRESSION[i]))
			# Sit in the player's wake, then pull out to pass.
			if gap< -12. and gap> -75. and absf(e.x-x)<2.2 and absf(e.deck-pilot.deck)<1.5:
				desired=maxf(desired,minf(player_speed+6.,CATCH_CAP))
			if gap<9. and gap> -25. and absf(goal-x)<3.4 and absf(e.deck-pilot.deck)<2.:
				goal=_pass_lane(e.x,x)
	else:
		goal=GRID_X[i]
	var u:float = e.s-road.HIGH
	var upstairs:bool=act==1 and e.grid==0 and u> -140. and u<road.SKY_LENGTH
	if upstairs:
		goal = road.energy_line(u) if u>=0. else 4.2
		if u>=0. and pilot.upper and absf(gap)<24.:
			goal = 6.78 if x<4.2 else 1.62
	var relay:=express==3 and prev_s>=Track.Night.START-1600. and prev_s<Track.Night.START+8170.
	if relay:
		var order:Vector2=road.get_parent().night.relay_drive(e,Vector2(desired,goal))
		desired=order.x
		goal=order.y
	# Commit to the current passing side before the hulls overlap. Only limit
	# the AI's steering. A player steering into the rival still makes contact.
	if absf(gap)<(8. if relay else 15.) and absf(e.deck-pilot.deck)<1.5:
		var dx:=e.x-prev_x
		var side:=signf(dx) if absf(dx)>.15 else signf(goal-prev_x)
		var clearance:=e.half+BODY_X+.26
		var bound:=prev_x+side*clearance
		if absf(dx)>.15 and side*(goal-bound)<0.:
			goal=bound
		if upstairs and u>=0.: goal=clampf(goal,1.62,6.78)
	var acceleration:=110. if e.boost_left>0. or e.gate_left>0. else float(LAUNCH[i])
	if e.strip_left>0.: acceleration=200.
	elif e.flow_left>0. or desired>float(NITRO[i]): acceleration=maxf(acceleration,140.)
	if difficulty>0:
		if e.strip_left>0.: acceleration=285. if expert else 235.
		elif e.boost_left>0.: acceleration=172. if expert else 130.
	var response:=82. if e.pace>desired else acceleration
	if difficulty>0 and e.pace>desired: response=165. if e.traffic_cap<INF else 43.
	if relay: response=maxf(response,245.)
	e.pace=move_toward(e.pace,desired,dt*response)
	var next:=e.s+e.pace*dt/course.metric(e.s,e.x)
	var fan:=course.fan(e.s)
	if course.interchange(e.s)>0.:
		fan=course.interchange(e.s)
		var arm:float=[-1.,1.,0.,-1.,1.][e.grid]
		if course.divided(e.s): arm=course.branch(e.s,e.x)
		if e.s>=course.merge: arm=0.
		var stripe:=arm*Track.WING+float([-4.,4.,0.,4.,-4.][e.grid])
		goal=lerpf(clampf(goal,-8.35,8.35),stripe,fan)
		if absf(gap)<20. and absf(goal-x)<3.6: goal=x+(3.9 if e.x>x else -3.9)
	elif fan>0.:
		var wing:=float([-1,1,0,-1,1][e.grid])
		if e.s>=Track.SPLIT: wing=course.branch(e.s,e.x)
		var line:=wing*Track.WING+float([-3,3,0,3,-3][e.grid])
		if e.s>=Track.JOIN: line=clampf(goal,-8.35,8.35)
		goal=lerpf(clampf(goal,-8.35,8.35),line,fan)
		if absf(gap)<18. and absf(x-goal)<3.4:
			goal=x+(3.6 if e.x>=x else -3.6)
	elif act==3 and course.harbour(e.s)>0.:
		# Choose an entry line on the common deck. Commit to the same
		# branch predicate as the player, including a missed entry.
		var wing:=float([-1,1,0,0,0][e.grid])
		if course.overhead(e.s):
			wing=course.branch(e.s,e.x)
			e.exit_side=wing
		elif e.s>=Track.Skyway.JOIN:
			wing=e.exit_side
		var stripe:=wing*Track.WING+float([-4,4,0,-4,4][e.grid])
		fan=course.harbour(e.s)
		goal=lerpf(clampf(goal,-8.35,8.35),stripe,fan)
		if absf(gap)<24. and absf(goal-x)<3.6:
			goal=x+(3.8 if e.x>=x else -3.8)
	else:
		goal=clampf(goal,-8.35,8.35)
	if act==1:
		for hole:float in road.GAPS:
			if next>hole-425. and next<hole+48.:
				goal=Track.ramp_lane(hole)+(e.grid-2)*1.25
	var lane:=course.bounds(next,e.x)
	if e.shove_speed!=0.:
		e.x=_slide(e,next,dt)
		if upstairs and u>=0.: e.x=clampf(e.x,1.62,6.78)
	else:
		e.x=clampf(move_toward(e.x,goal,dt*(STEER_RATE[difficulty]+fan*9.)),lane.x,lane.y)
	e.s=next
	e.air=Track.Dusk.height(e.s) if act==0 else 0.
	if course.finale(e.s)>=0.: e.air=Track.Night.lift(course.stage(),course.finale(e.s))
	if act==1:
		if i==0:
			u=e.s-road.HIGH
			e.deck=road.elevation(u)
		for hole:float in road.GAPS:
			e.air+=Track.ramp_height(e.s-hole+Track.HALF_GAP)
	elif act==3 and events:
		for pad in events.pads:
			if e.s>=pad.x and e.s<pad.x+pad.y and absf(e.x-pad.z)<pad.w: e.gate_left=maxf(.65,e.gate_left)
	if act>=0 or express>=0:
		# Gates exist even when the player is kilometres away and the
		# corresponding pickup mesh has not been allocated (or was recycled).
		for station in race_gates:
			if e.old_s<station and e.s>=station and e.deck<1. and (not course.split(station) or e.x< -Track.HALF):
				e.gate_left=Arcade.GATE_SECONDS
	e.shell.rotation.z=(e.old_x-e.x)*1.7
	if relay:
		var yaw:float=-atan2(e.x-e.old_x,maxf(.7,e.s-e.old_s))
		e.shell.rotation.y=lerpf(e.shell.rotation.y,yaw,1.-exp(-dt*10.))
		e.shell.rotation.z=e.shell.rotation.y*1.25
	elif express==3: e.shell.rotation.y=0.
	if practice: return
	for p in items:
		if not p.active or e.old_s>=p.s or e.s<p.s or e.deck>=1.: continue
		if act<0 and p.kind==&"gate": e.gate_left=Arcade.GATE_SECONDS
		if p.kind==&"cell" and race_clock>1.35 and absf(p.x-e.x)<1.35:
			p.active=false
			p.mesh.hide()
			e.recharge=maxf(0.,e.recharge-.18)
			e.focus+=14.

func _catch_up(e:Actor,gap:float,desired:float) -> float:
	if act==4 or (act<0 and express<0) or player_finish<INF or race_clock<4.: return desired
	if gap< -60.:
		var chase:=lerpf(1.,1.14,smoothstep(60.,700.,-gap))*float(CATCH[e.grid])
		desired=maxf(desired,minf(player_pace*chase,CATCH_CAP))
	elif gap>120. and player_pace>60. and origin+Book.FINISH-e.s>600.:
		# A stalled player does not hold the race up.
		var hold:=player_pace*lerpf(1.15,.85,smoothstep(120.,600.,gap))
		desired=maxf(float(CRUISE[e.grid])*.75,minf(desired,hold))
	return desired

# The strip a rival is riding or lining up for: x = line, y = half width.
func _strip_line(e:Actor) -> Vector2:
	if not events or e.deck>=1. or e.air>.3: return Vector2.INF
	var take:=float(STRIP_TAKE[e.grid])
	if difficulty==2: take=1.
	elif difficulty==1: take=lerpf(take,1.,.46)
	var ahead:=maxf(150.,e.pace*(1.1 if difficulty==2 else .86)) if difficulty>0 else 150.
	if act==3:
		for pad in events.pads:
			if pad.x-e.s>ahead: break
			if pad.x+pad.y>e.s and _roll(e,pad.x)<take: return Vector2(pad.z,pad.w if e.s>=pad.x or difficulty==0 else 0.)
	for ev in (events.schedule if act<0 and express<0 else race_strips):
		if ev.start-e.s>ahead or e.s>=ev.end(): continue
		if _roll(e,ev.start)>=take: continue
		if ev.kind==events.TIDE:
			var u:=clampf((e.s-ev.start)/ev.length,0.,1.)
			var ph:float=events.phase if ev==events.active else ev.phase
			var scale:=1. if absf(ev.bias)<3. else .58
			var mid:float=ev.bias+ev.side*scale*2.52*sin(u*TAU-ph)
			var split:=3.34*scale*Track.window(u,.13,.38,.60,.86)
			return Vector2(mid-split if absf(e.x-mid+split)<absf(e.x-mid-split) else mid+split,events.RADIUS if e.s>=ev.start or difficulty==0 else 0.)
		# A branch stripe only counts once the rival is already on that branch.
		var stripe:float=ev.side*Track.WING
		if absf(e.x-stripe)<3.55: return Vector2(stripe,3.55 if e.s>=ev.start or difficulty==0 else 0.)
	return Vector2.INF

# Stable per-pilot coin flip, so a replayed race makes the same choices.
func _roll(e:Actor,key:float) -> float:
	return fposmod(sin(float(e.grid)*12.9898+key*.0781)*43758.5453,1.)

func _pass_lane(from:float,obstacle:float) -> float:
	var side := 1. if from>=obstacle else -1.
	if absf(obstacle+side*3.9)>8.35: side = -side
	return obstacle+side*3.9

func _recover(dt:float) -> void:
	for e in rivals:
		if e.active or e.recovery<=0.: continue
		e.recovery=maxf(0.,e.recovery-dt)
		if e.recovery>0.: continue
		_place(e,&"racer",e.s,e.x,false,-e.grid-1)
		e.pace=0.
		e.boost_left=0.
		e.gate_left=0.
		e.live=true

static func laser_x(time: float, rate:=TRAVEL) -> float:
	return pingpong(maxf(0.,time)*rate,SWEEP*2.)-SWEEP

func _motion(e: Actor, s: float, x: float, speed: float, dt: float) -> void:
	e.old_x = e.x
	e.old_s = e.s
	if e.grid>=0:
		if e.finish_time<INF:
			# Coast through the arch without blocking later finishers.
			e.s+=e.pace*dt
			if e.s>=origin+Book.FINISH+95.: _retire(e)
			return
		_rival_step(e,x,dt)
		if (act>=0 or express>=0) and e.s>=origin+Book.FINISH:
			e.finish_time=_cross_time(e.old_s,e.s,dt)
			e.resolved=true
		return
	var gap := e.anchor-s
	if not e.live:
		if gap>e.lead:
			return
		e.live = true
		e.old_s = e.anchor-e.ratio*(e.anchor-prev_s)
	e.s = e.anchor-e.ratio*gap
	if e.kind==&"laser":
		if e.alarm_time<0.:
			e.alarm_time = 0.
			bus.event.emit(&"warning",&"laser",e.s,e.x,WARNING)
		e.alarm_time += dt
		if e.alarm_time>=WARNING and gap<=252.:
			if e.sweep_time<0.:
				e.sweep_time = 0.
				bus.event.emit(&"sweep",&"laser",e.s,e.x,e.alarm_time)
				if not e.portal and e.hot: bus.event.emit(&"scene",&"sweep",e.s,e.x,0.)
			e.sweep_time += dt
			if not e.portal: e.x = e.direction*laser_x(e.sweep_time,e.sweep_rate)
		if act==2:
			e.hot = fposmod(beat,4.)<3.
			if not e.portal: e.x = e.direction*laser_x(beat,4.6)
		e.low.visible = e.hot and e.portal
		e.slider.visible = e.hot and not e.portal
		if gap>0. and gap<projection.y:
			projection = Vector4(e.x,gap,1. if e.hot else .25,OPEN_HALF if e.portal else 0.)
		e.alarm.visible = fmod(e.alarm_time,.36)<.23
		e.slider.position.x = e.x
	elif e.kind==&"patrol":
		if e.turn_time<0. and gap<=speed*(2.5 if act==3 else 2.26)+4.:
			e.turn_time = 0.
			e.to_x = clampf(x,-5.6,5.6)
			# Do not cut across a marked trail or the overtaking formation.
			if events and events.active and e.anchor>=events.active.start-125. and e.anchor<events.active.end()+185.:
				e.to_x=signf(e.from_x)*7.35
			e.lamp.visible = true
			e.lamp.rotation.y = 0. if e.to_x>e.from_x else PI
			e.lamp.position.z = 0. if e.to_x>e.from_x else 4.38
			bus.event.emit(&"warning",&"patrol",e.s,e.x,e.to_x)
		elif e.turn_time>=0.:
			var old := e.turn_time
			e.turn_time += dt
			var sign_x := signf(e.to_x-e.from_x)
			var t := e.turn_time
			e.lamp.rotation.y = 0. if sign_x>0. else PI
			e.lamp.position.z = 0. if sign_x>0. else 4.38
			e.lamp.visible = t<1.93 and fmod(t,.25)<.176
			# Resume a patrol's sweep gradually after a pass.
			e.x = move_toward(e.old_x,lerpf(e.from_x,e.to_x,smoothstep(1.,2.21,t)),24.*dt)
			e.shell.rotation.z = -sign_x*.137*smoothstep(0.,.32,t)*(1.-smoothstep(1.65,2.21,t))
			if old<1. and t>=1.:
				bus.event.emit(&"turn",&"patrol",e.s,e.x,e.to_x)
				if gap>0. and absf(e.to_x-e.from_x)>1.:
					bus.event.emit(&"scene",&"turn",e.s,e.x,0.)
			if t>3.48:
				e.turn_time = 0.
				var origin := e.from_x
				e.from_x = e.to_x
				e.to_x = origin
				bus.event.emit(&"warning",&"patrol",e.s,e.x,e.to_x)

# Reserve the auto-guided line without changing the player's speed,
# the rival's race distance or the choice of branch. Commit to one side.
func _yield_strip(e:Actor,s:float,x:float,dt:float) -> void:
	var side:=e.strip_side
	e.strip_side=0.
	if difficulty>0 and e.grid>=0: return
	if not events or not events.following or e.kind not in [&"racer",&"patrol",&"hauler"]: return
	if e.launched or absf(pilot.air+pilot.deck-e.air-e.deck)>2.1: return
	if course.split(s) and course.split(e.s) and course.branch(s,x)!=course.branch(e.s,e.x): return
	var gap:=e.s-s
	var depth:=BODY_S+e.depth+.65
	var pace:=(s-prev_s)/maxf(dt,.00001)
	var closing:=pace-(e.s-e.old_s)/maxf(dt,.00001)
	if gap< -depth-1. or gap>depth+8.+maxf(0.,closing)*.82: return
	var eta:=clampf((gap-depth)/maxf(1.,closing),0.,.82)
	var line:float=events.guide_ahead(s,pace,eta)
	# A marked ramp is a launch, not a blocked lane.
	if e.ramp_truck and gap>5. and absf(e.x-line)<RAMP_CATCH: return
	var width:=BODY_X+e.half+.65
	if side==0. and absf(e.x-line)>width+.55 and absf(e.x-x)>width+.55: return
	var lane:=course.bounds(e.s,e.x)
	if side==0.:
		var offset:=e.old_x-line
		side=signf(offset) if absf(offset)>.25 else (1. if line<(lane.x+lane.y)*.5 else -1.)
		# If another vehicle is already alongside, take the open shoulder.
		if absf(offset)<width*.65:
			for other in actors:
				if other==e or not other.live or other.kind not in [&"racer",&"hauler",&"patrol"]: continue
				if absf(other.s-e.s)>e.depth+other.depth+3. or absf(other.deck-e.deck)>2.: continue
				if absf(other.x-line-side*(width+.46))<e.half+other.half+.3:
					side=-side
					break
	if line+side*width<lane.x or line+side*width>lane.y: side=-side
	e.strip_side=side
	var target:=line+side*(width+.46)
	var goal:=maxf(e.x,target) if side>0. else minf(e.x,target)
	var next_x:=move_toward(e.old_x,goal,dt*13.)
	# The pilot can engage with less than a hull length to spare. Reserve
	# clearance even then, without granting invulnerability beyond the strip.
	var edge:=x+side*width*(1.-smoothstep(depth,depth+6.,absf(gap)))
	if absf(gap)<depth+6. and side*(next_x-edge)<0.: next_x=edge
	e.x=clampf(next_x,lane.x,lane.y)

# Continuous relative sweep in the shared (lateral, station) road frame.
# The laser is a cylinder: a swept point against a rounded hull rectangle.
static func _box(a: Vector2, b: Vector2, w: float, d: float) -> bool:
	var v := b-a
	var lo := 0.
	var hi := 1.
	if absf(v.x)<.000001:
		if absf(a.x)>w: return false
	else:
		var u := (-w-a.x)/v.x
		var t := (w-a.x)/v.x
		lo = maxf(lo,minf(u,t))
		hi = minf(hi,maxf(u,t))
	if absf(v.y)<.000001:
		return lo<=hi and absf(a.y)<=d
	var p := (-d-a.y)/v.y
	var q := (d-a.y)/v.y
	return maxf(lo,minf(p,q))<=minf(hi,maxf(p,q))

static func laser_contact(a: Vector2, b: Vector2) -> bool:
	var r := Art.RADIUS
	if _box(a,b,BODY_X+r,BODY_S) or _box(a,b,BODY_X,BODY_S+r):
		return true
	var v := b-a
	for i in 4:
		var corner := Vector2(BODY_X if i%2 else -BODY_X,BODY_S if i<2 else -BODY_S)
		var p := a+v*clampf((corner-a).dot(v)/maxf(v.length_squared(),.0000001),0.,1.)
		if p.distance_squared_to(corner)<=r*r:
			return true
	return false

# Swept relative motion in road space. The nose tapers before the broad engine pods.
# Clearance depends on both vehicles, including the low roof of the racing skiff.
static func hull_contact(a:Vector2,b:Vector2,other_half:float,other_depth:float) -> bool:
	for section:Vector3 in [Vector3(-.84,1.24,1.22),Vector3(.81,.94,.72),Vector3(1.97,.43,.65)]:
		var radius := Vector2(other_half+section.y,other_depth+section.z)
		var center := Vector2(0.,section.x)
		var start := (a+center)/radius
		var finish := (b+center)/radius
		var point := Geometry2D.get_closest_point_to_segment(Vector2.ZERO,start,finish)
		if point.length_squared()<=1.: return true
	return false

func _finish_pass(e:Actor) -> void:
	passed+=1
	bus.event.emit(&"pass",e.kind,e.s,e.x,e.minimum)
	if e.minimum>0. and e.minimum<NEAR and bus.immunity<=0.:
		pilot.graze_age=.19
		pilot.graze_side=e.graze_side
		bus.reward(&"shift_near" if e.graze_shift else &"near",e.s,e.x)
	e.minimum=INF
	e.resolved=e.grid<0

func _slide(e:Actor,station:float,dt:float) -> float:
	var lane:=course.bounds(station,e.x)
	var next:=clampf(e.x+e.shove_speed*dt,lane.x,lane.y)
	e.shove_speed=move_toward(e.shove_speed,0.,dt*60.)
	return next

func _push_racer(e:Actor,x:float,style:StringName) -> void:
	var strong:=style!=&"rub"
	var lane:=course.bounds(e.s,e.x)
	var side:float=signf(e.x-x) if absf(e.x-x)>.1 else pilot.side
	if (side>0. and lane.y-e.x<.8) or (side<0. and e.x-lane.x<.8):
		side=-side
	e.shove_speed=side*(21. if strong else 15.)
	if e.grid>=0: bus.event.emit(&"bump",style,e.s,e.x,float(e.grid))
	e.minimum=INF
	e.touched=true
	e.resolved=true
	if strong:
		bus.event.emit(&"scene",&"push",e.s,x,0.)
		pilot.kick=.32
		Audio.play_once(&"scrape",-3.)

func _resolve(e: Actor, s: float, x: float, wall_hit: bool) -> void:
	if course.split(s) and course.split(e.s) and course.branch(s,x)!=course.branch(e.s,e.x):
		e.minimum=INF
		return
	var a := Vector2(prev_x-e.old_x,prev_s-e.old_s)
	var b := Vector2(x-e.x,s-e.s)
	var depth := BODY_S+e.depth
	var height:float = pilot.deck+pilot.air
	if e.grid>=0:
		if absf(pilot.deck-e.deck)>1.5:
			e.minimum=INF
			return
		height = absf(height-e.deck-e.air)
	if e.ramp_truck:
		# At boost speed the ship reaches the roof in 2–3 ticks. Lift by
		# relative distance along the ramp, then continue the ballistic arc.
		var entering:bool=height<.1 or (pilot.rise>0. and height<Art.RAMP_TOP)
		if not e.launched and -b.y<=Art.RAMP_FOOT and -b.y>5. and absf(b.x)<RAMP_CATCH and entering and not pilot.dive:
			if pilot.air<=0.: pilot.jump()
			Audio.play_once(&"slingshot",-4.)
			pilot.spring_speed=-2.8
			e.launched=true
			bus.event.emit(&"launch",&"hauler",s,x,0.)
			road.get_parent().flight.takeoff(e)
		if e.launched and -a.y>5. and b.y<0.:
			var progress:=clampf((Art.RAMP_FOOT+b.y)/(Art.RAMP_FOOT-5.),0.,1.)
			pilot.air=maxf(pilot.air,Art.RAMP_TOP*progress)
			if not pilot.dive: pilot.rise=11.4+2.2*smoothstep(90.,210.,road.get_parent().speed)
			height=pilot.deck+pilot.air
		# Braking over a ramp must not let the hull sink through the roof.
		if e.launched and absf(b.y)<=depth and absf(b.x)<e.half+BODY_X:
			pilot.air=maxf(pilot.air,Art.RAMP_TOP)
			if pilot.air<=Art.RAMP_TOP: pilot.rise=maxf(pilot.rise,0.)
			height=pilot.deck+pilot.air
	if e.kind in [&"hauler",&"racer"] and not e.launched and -b.y>WAKE_MIN and -b.y<WAKE_RANGE and absf(b.x)<2.25 and height<1.:
		drafting = true
		if draft_source==null or e.s<draft_source.s: draft_source=e
	# A forced pass may begin inside the previous frame's swept bounds.
	# Neither a crash nor a free takedown/near-miss belongs to that pass.
	if e.strip_side!=0. and events and events.following:
		e.minimum=INF
		if e.grid<0 and b.y>depth+.5: _finish_pass(e)
		return
	var can_strike := e.kind in [&"patrol",&"racer"] and height<1.35
	# One impulse on touchdown. The fading light must never hit pursuing cars.
	var slam:bool = pilot.wave==pilot.WAVE_LIFE and pilot.wave_upper==pilot.upper \
		and pilot.wave_center.distance_squared_to(Vector2(e.x,e.s))<pilot.WAVE_RADIUS*pilot.WAVE_RADIUS
	var dash:bool = pilot.dash>0. and absf(b.x)<e.half+1.62 and absf(b.y)<3.9 and (b.x*pilot.side<=0. or a.x*b.x<=0.)
	var powered:bool = (bus.mode==&"manual" or bus.flow_left>0.) and not e.yielding and a.y<=1.
	var ram:bool = powered and hull_contact(a,b,e.half,e.depth)
	if can_strike and (dash or slam or ram):
		var style:=&"slam" if slam else (&"dash" if dash else &"ram")
		if e.kind==&"racer":
			_push_racer(e,x,style)
			return
		var side:float = signf(e.x-x) if absf(e.x-x)>.1 else pilot.side
		wrecks[next_wreck].launch(e,s,side,style)
		next_wreck=(next_wreck+1)%wrecks.size()
		pilot.burst(e.x,side,style)
		pilot.kick=.48 if style==&"ram" else .72
		pilot.shove=-side*.44 if dash else 0.
		pilot.spring_speed=-4. if not slam else -8.
		bus.reward(&"kill",e.s,e.x)
		_retire(e)
		return
	# A pursuing rival must clear the player's nose before cutting back in.
	if e.grid>=0:
		# Pay only a completed overtake, before rear-quarter yielding hides
		# the rival. A retreat or a pass from behind cancels the sample.
		if not e.yielding and b.y>depth and a.y<=depth and e.minimum<INF:
			_finish_pass(e)
		# After a clean pass a rival can close again before the hull lengths
		# fully separate. Do not turn that rear approach into a blind hit.
		var returning:=a.y>BODY_S and b.y<a.y and absf(a.x)>BODY_X+e.half+.16
		if a.y>depth or b.y>depth or returning: e.yielding=true
		if b.y< -depth or absf(b.x)>BODY_X+e.half+.16 and b.y<0.: e.yielding=false
		if e.yielding or b.y< -depth:
			e.minimum=INF
			return
	if e.kind==&"wall" and wall_hit:
		for i in pilot.sweep.get_collision_count():
			if pilot.sweep.get_collider(i)==e.wall.body:
				e.touched=true
				break
	elif e.kind!=&"wall" and minf(a.y,b.y)<=depth+.12 and maxf(a.y,b.y)>=-depth-.7:
		if e.kind==&"laser":
			if e.portal:
				# A whole crossing samples one beat, even at the edge of a dark beat.
				if a.y<0. and b.y>=0.:
					var center:=lerpf(a.x,b.x,-a.y/(b.y-a.y))
					e.touched=e.hot and (absf(center)>OPEN_HALF-BODY_X or height>1.1)
					if absf(center)<2.05 and height<.6 and not e.touched:
						bus.reward(&"upper",e.s,x)
						bus.event.emit(&"scene",&"portal" if e.hot else &"passlight",e.s,x,0.)
						bus.extend_burst(&"clearance",.54)
			else: e.touched=e.hot and laser_contact(a,b)
		else:
			var clearance := 2.04 if e.kind==&"hauler" else (1.36 if e.kind==&"patrol" else 1.07)
			e.touched = not e.launched and height<clearance and hull_contact(a,b,e.half,e.depth)
	if a.y<0. and b.y>=0. and not e.touched and pilot.air>.6:
		if (e.kind in [&"racer",&"patrol",&"hauler"] and absf(b.x)<e.half and pilot.deck<=e.deck+.1 and height>1.):
			pilot.cleared_jump=true
			bus.event.emit(&"scene",&"over",s,x,0.)
	if e.touched:
		if bus.mode==&"manual" and not e.portal and not e.ramp_truck:
			if e.kind in [&"patrol",&"racer"]:
				# A rear overlap is harmless, but must not retire a pursuing rival.
				return
			# Split the obstacle at the point of contact, even on a wing hit.
			var side:float=signf(e.x-x) if absf(e.x-x)>.1 else pilot.side
			var debris:=wrecks[next_wreck]
			debris.launch(e,s,side,&"ram")
			debris.origin_x=clampf(e.x,x-.8,x+.8)
			next_wreck=(next_wreck+1)%wrecks.size()
			pilot.kick=.76
			pilot.burst(e.x,side,&"ram")
			var broken:=&"breakwall" if e.kind==&"wall" else (&"breaktruck" if e.kind==&"hauler" else &"breaklaser")
			bus.event.emit(&"scene",broken,s,x,0.)
			Audio.play_once(&"detonate",-3.)
			_retire(e)
			return
		e.resolved = true
		e.minimum = INF
		if e.kind==&"wall":
			# Keep the struck panel visible throughout the contact freeze.
			e.wall.body.collision_layer = 0
		elif e.grid>=0:
			e.pace*=.84
			e.boost_left=0.
		var offset:=absf(b.x)/(BODY_X+e.half)
		var vehicle:=e.kind in [&"hauler",&"racer",&"patrol"]
		# Wing tips glance off each other. Running into a rival only costs
		# speed. A nose/body impact with other traffic takes a shield.
		if e.kind==&"racer":
			_push_racer(e,x,&"rub")
			bus.side_contact(e.x,x,offset,lerpf(.24,.095,smoothstep(0.,.53,offset)) if offset<.53 else -1.)
		elif vehicle and offset>=.53:
			bus.side_contact(e.x,x,offset)
		else:
			bus.damage(e.kind,e.s,e.x,x,e.portal)
		return
	if absf(b.y)<=depth and height<1. and e.hot and (not e.low or not e.low.visible) and (e.grid<0 or b.y>=a.y):
		var margin:=absf(b.x)-e.half-BODY_X
		if margin<e.minimum:
			e.minimum=margin
			e.graze_side=-signf(b.x)
			e.graze_shift=pilot.dash>0.
	if e.grid<0 and b.y>depth+.5: _finish_pass(e)

func close_relay() -> void:
	for e in visitors: _retire(e)

func open_relay(event) -> void:
	joined=0
	borrowed=false
	for i in visitors.size():
		var e:=visitors[i]
		e.active=true
		e.resolved=false
		e.touched=false
		e.minimum=INF
		e.direction=event.side*(1. if i%2 else -1.)
		e.anchor=event.start+event.length*(.32+.053*i)
		e.s=-INF
		e.from_x=e.direction*(4.65 if i%4<2 else 8.75)
		e.shove_speed=0.

# Sloping side streams merge in front of the pilot. The approach is
# non-solid until each hull is on the road, with a permanent centre gap.
func _relay(evt,s:float,x:float,dt:float) -> void:
	for i in visitors.size():
		var e:=visitors[i]
		if not e.active: continue
		e.old_s=e.s
		e.old_x=e.x
		# Keep moving past a braking pilot. Once back on the gas, close
		# smoothly instead of ever teleporting the convoy back into place.
		var target:=lerpf(e.anchor,s,.59)
		e.s=maxf(e.s+dt*42.,target)
		if e.s>evt.end()+38. or e.s-s>742.:
			_retire(e)
			continue
		var u:=clampf((evt.start+.14*evt.length-e.s)/296.,0.,1.)
		var sep:=e.s-s
		if e.shove_speed!=0.:
			e.from_x=_slide(e,e.s,dt)
		e.x=e.from_x+e.direction*114.*u*u
		var h:=38.*u*u
		if sep< -10.:
			_retire(e)
			continue
		e.root.visible=sep<520. and u<.998
		if not e.root.visible: continue
		var pose:=course.frame(e.s,e.x)
		e.root.transform=pose.translated_local(Vector3.UP*(1.04+h)).rotated_local(Vector3.UP,e.direction*atan(.77*u))
		e.shell.rotation.z=-e.direction*u*.46
		e.shell.transparency=maxf(smoothstep(.69,.99,u),smoothstep(2.,7.,-sep))
		e.trail.scale.z=clampf((sep-3.)/17.,.003,1.6)
		if u>0.: continue
		if not e.live:
			e.live=true
			joined+=1
			e.old_s=e.s
			e.old_x=e.x
		if not e.resolved:
			_resolve(e,s,x,false)
			if draft_source==e: borrowed=true

func _update_visuals(s: float, time: float) -> void:
	art.launch_surface.set_shader_parameter("clock",time)
	var guide:=Vector4.ZERO
	art.beam.set_shader_parameter("clock",time)
	art.field.set_shader_parameter("clock",time)
	for e in actors:
		if not e.active or not e.live or e.kind==&"wall":
			continue
		if e.s<s-35.:
			e.root.hide()
			continue
		e.root.visible = e.s-s<PREVIEW if e.kind==&"laser" else e.s-s<370.
		if not e.root.visible: continue
		if e.ramp_truck:
			var foot:=e.s-s-Art.RAMP_FOOT
			var locked:bool=absf(e.x-pilot.lateral)<RAMP_CATCH
			var alignment:=1. if locked else 0.
			var fade:float=(1.-smoothstep(118.,227.,foot))*smoothstep(-3.,7.,foot)
			e.ramp.set_instance_shader_parameter("link",alignment*fade)
			if not e.launched and not e.touched and fade>0. and pilot.deck<1. and (guide.w<=0. or foot<guide.y):
				guide=Vector4(e.x,foot,RAMP_CATCH,fade*(.38+.62*alignment))
		if e.kind==&"laser":
			e.root.transform = course.frame(e.s)
		else:
			var h := Art.HAULER_Y if e.kind==&"hauler" else 1.04
			var behind:=s-e.s
			if e.grid>=0:
				e.shell.transparency=smoothstep(4.6,8.,behind)
				var pass_by:=course.overhead(s) and absf(pilot.lateral)>Track.HALF and absf(e.x)<Track.HALF
				var streak:=Track.window(s,38860.,38968.,39140.,39214.) if pass_by else 0.
				if events and e.grid>=2:
					streak=maxf(streak,events.convoy*smoothstep(6.,22.,-behind))
				e.trail.visible=streak>0. and behind<0.
				if e.trail.visible:
					e.trail.scale.z=.01+streak*clampf(e.pace/80.,.74,1.42)
			else:
				# Keep the collision freeze intact. Fade passed traffic before
				# the chase camera passes through the back of a truck.
				var fade:=smoothstep(1. if e.launched else 3.8,7.,behind)
				e.shell.transparency=fade
				if e.ramp_truck: e.ramp.transparency=fade
				if e.kind==&"patrol": e.lamp.transparency=fade
			e.root.transform = course.frame(e.s,e.x).translated_local(Vector3.UP*(h+e.deck+e.air+.065*sin(time*4.+e.serial)))
	road.asphalt.set_shader_parameter("ramp_guide",guide)
	for p in items:
		if not p.active: continue
		p.mesh.visible = p.s-s<283.
		if not p.mesh.visible: continue
		var pose := course.frame(p.s,p.x)
		if p.kind!=&"gate":
			pose.origin += pose.basis.y*(1.14+sin(time*3.8+p.s*.092)*.16)
			var spin := time*2.58 if p.kind==&"cell" else sin(time*2.56)*.59
			pose = pose.rotated_local(Vector3.UP,spin)
		else:
			p.veil.position.y = sin(time*3.)*.08
			if not course.split(p.s): pose=pose.scaled_local(Vector3(course.half_width(p.s)/Track.HALF,1.,1.))
		p.mesh.transform = pose

func _cross_time(before:float,after:float,dt:float) -> float:
	var fraction:=clampf((origin+Book.FINISH-before)/maxf(.00001,after-before),0.,1.)
	return race_clock-dt+dt*fraction

func beaten(e:Actor) -> bool:
	return player_finish<=e.finish_time

func standings(seconds:float) -> Array[Dictionary]:
	# Snapshot the actual line times. For pilots still racing, order by
	# remaining distance without inventing a finish or running the race ahead.
	var board:Array[Dictionary] = [{"driver":-1,"time":seconds,"remaining":0.}]
	for e in rivals:
		board.append({"driver":e.grid,"time":e.finish_time,"remaining":maxf(0.,origin+Book.FINISH-e.s)})
	board.sort_custom(func(a:Dictionary,b:Dictionary) -> bool:
		if a.time!=b.time: return a.time<b.time
		if a.time==INF and a.remaining!=b.remaining: return a.remaining<b.remaining
		return a.driver<b.driver)
	return board

func margin(e:Actor) -> String:
	if e.finish_time<INF:
		var delta:=e.finish_time-player_finish
		if absf(delta)<.000001: return "同时冲线"
		return ("领先" if delta>0. else "落后")+" %.3f 秒"%absf(delta)
	return "领先 %d 米"%maxi(0,roundi(origin+Book.FINISH-e.s))

func end_race() -> void:
	stream.hide()
	draft_source=null
	drafting=false
	for e in actors:
		var in_shot := e.grid>=0 and e.root.visible and e.shell.transparency<1.
		_retire(e)
		if in_shot:
			e.root.show()
			e.trail.hide()
	for p in items:
		p.active=false
		p.mesh.hide()

func finish_shot(s:float,seconds:float) -> void:
	# Ease nearby craft out of the tracking shot without moving their
	# recorded positions or resolving another collision beyond the line.
	for e in rivals:
		if not e.root.visible: continue
		var at := e.s+e.pace*.42*seconds
		if seconds>=.68 or at<s-9. or at>s+370.:
			e.root.hide()
			continue
		e.root.transform = course.frame(at,e.x).translated_local(Vector3.UP*(1.04+e.deck+e.air))
		e.shell.transparency = maxf(e.shell.transparency,maxf(smoothstep(.04,.68,seconds),smoothstep(4.6,8.,s-at)))

func advance(s: float, x: float, speed: float, time: float, dt: float, wall_hit: bool) -> void:
	draft_source = null
	drafting = false
	projection = Vector4(0.,600.,0.,0.)
	if act==2: beat = Audio.pulse(Book.IN_POINTS[2]+time)
	race_clock += dt
	player_speed = speed
	player_pace += (speed-player_pace)*(1.-exp(-dt/2.4))
	if (act>=0 or express>=0) and s>=origin+Book.FINISH and player_finish==INF:
		player_finish=_cross_time(prev_s,s,dt)
	_recover(dt)
	_plan(s,speed)
	var visible_count := 0
	for e in actors:
		if not e.active: continue
		_motion(e,s,x,speed,dt)
		if e.live and not e.resolved:
			_yield_strip(e,s,x,dt)
			_resolve(e,s,x,wall_hit)
		if not e.active: continue
		# One decision per ramp, after resolving this tick's actual launch.
		if e.ramp_truck and e.live and prev_s<e.anchor and s>=e.anchor and not e.touched and not e.launched:
			if absf(x-e.x)>3.6 and pilot.air<.2: bus.event.emit(&"bypass",&"ramp",s,e.x,0.)
		if e.grid>=0 and e.finish_time==INF and e.touched and absf(s-e.s)>7.:
			e.touched=false
			e.resolved=false
		if e.grid<0 and s-e.s>16.:
			_retire(e)
		elif e.live:
			visible_count += 1
	if events and events.active and events.active.kind==events.RALLY: _relay(events.active,s,x,dt)
	rank = 1
	for e in rivals:
		if e.finish_time<player_finish or (player_finish==INF and (e.live or e.recovery>0.) and e.s>s):
			rank+=1
	following_guide = act==3 and guide_side!=2 and course.overhead(s) and s<39420. \
			and absf(x-guide_side*Track.WING)<2.8 and pilot.air<1.
	if following_guide: drafting = true
	if drafting and speed>20.:
		bus.energy = minf(100.,bus.energy+40.*dt)
	pool_peak = maxi(pool_peak,visible_count)
	for p in items:
		if not p.active: continue
		var gate := p.kind==&"gate"
		var collected := false
		# Half-open interval: a still visible gate can't pay twice on an exact tick.
		if prev_s<p.s and s>=p.s:
			var at_x := lerpf(prev_x,x,(p.s-prev_s)/maxf(.00001,s-prev_s))
			var inside:=course.branch(p.s,at_x)==course.branch(p.s,p.x)
			var pad:=p.kind==&"repair" and act==0 and course.split(p.s)
			collected = pilot.deck<1. and inside and (gate or ((pad or absf(at_x-p.x)<1.56) and pilot.air<2.))
			if collected:
				bus.reward(p.kind,p.s,at_x if gate else p.x)
			elif inside:
				bus.event.emit(&"miss_pickup",p.kind,p.s,p.x,0.)
		if (collected and not gate) or s>p.s+12.:
			p.active = false
			p.mesh.visible = false
	for pieces in wrecks: pieces.advance(course,s,dt)
	_update_visuals(s,time)
	_show_stream(s,time)
	prev_s = s
	prev_x = x
