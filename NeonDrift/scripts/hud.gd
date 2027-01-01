extends Control
const Geo = preload("res://scripts/geometry.gd")
const AQUA := Color("51f7ff")
const PINK := Color("ff347f")
const WHITE := Color("f8fbff")
const SOFT := Color("bbb6e2")
const MINT := Color("51ffb8")
const GOLD := Color("ffb541")
const DIM := Color("3e3259")
const BUS = preload("res://scripts/arcade.gd")
const Traffic = preload("res://scripts/director.gd")
var game
var stats: BUS
const DIAMOND:=Color("59baff")
var pickup_until:=-INF
var pickup_gain:=0
var note := ""
var note_stamp := -5.
var label := ""
var rear_strength:=Vector2.ZERO
var rear_colors: Array[Color]=[AQUA,AQUA]
var laser_visible := false
var laser_x := 0.
var laser_brake := false
var laser_arming := false
var impact_tint:=Vector3(.18,.59,.82)
var scrape_side:=0.
var exit_ready:=false
const DISTRICTS := ["DUSK GRID","MIDNIGHT FLUX","ULTRAVIOLET"]
var region := ""
var region_start := 0.
var region_alpha := 0.
var safe := Vector4.ZERO
var full_lens := Geo.paint(preload("res://shaders/lens.gdshader"))
var light_lens := Geo.paint(preload("res://shaders/lens_light.gdshader"))
var lens := full_lens

func use_light_lens(low:bool) -> void:
	lens=light_lens if low else full_lens
	$Lens.material=lens
var kmh := -1
var meters := -1
var tier := 0
var demo := false
var speed_label := ""

func _ready() -> void:
	var overlay := ColorRect.new()
	overlay.name = "Lens"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.material = lens
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.show_behind_parent = true
	add_child(overlay)

func show_sector(index: int, elapsed: float) -> void:
	region = "SECTOR %02d    /    %s" % [index+1,DISTRICTS[index%3]]
	region_start = elapsed

func connect_game(run: Node3D) -> void:
	game = run
	stats = game.arcade
	stats.event.connect(_feedback)

func reset_feedback() -> void:
	route_map.path.clear()
	pickup_until=-INF
	rear_strength=Vector2.ZERO
	note_stamp = -5.
	label = ""
	note = ""
	scrape_side=0.
	exit_ready=false
	laser_visible = false

func _project(s: float, x: float, height: float) -> Vector2:
	var pose: Transform3D = game.road.course.frame(s,x)
	var point: Vector3 = pose.origin+pose.basis.y*height+game.road.position
	if game.camera.is_position_behind(point):
		return Vector2(-500.,-500.)
	var screen: Vector2 = game.camera.unproject_position(point)
	return screen-Vector2((size.x-1920.)*.5,0.)

func _feedback(kind: StringName, source: StringName, _s: float, x: float, value: float) -> void:
	if kind==&"reward" and source in [&"cell",&"air"]:
		if game.elapsed>pickup_until: pickup_gain=0
		pickup_gain+=roundi(value)
		pickup_until=game.elapsed+1.25
	if kind==&"reward" and source in [&"near",&"shift_near",&"slam",&"kill"]:
		scrape_side=game.pilot.graze_side if source in [&"near",&"shift_near"] else 0.
		impact_tint=Vector3(1.,.54,.11) if source!=&"slam" else Vector3(.04,.7,1.)
		if source==&"kill":
			if game.pilot.impact_style==&"slam":impact_tint=Vector3(.04,.7,1.)
			if game.pilot.impact_style==&"dash":scrape_side=game.pilot.thrown.z
	if kind==&"scrape":
		scrape_side=signf(x)
		impact_tint=Vector3(1.,.22,.04)
		note_stamp=game.elapsed
		note="擦碰  -%d KM/H"%roundi(value)

func _scan() -> void:
	label = ""
	rear_strength=Vector2.ZERO
	laser_visible = false
	var closest := 112.
	for e in game.traffic.actors:
		if absf(game.pilot.deck-e.deck)>1.5 or not e.live or not e.active or e.touched or e.kind==&"wall": continue
		var course=game.road.course
		if course.split(game.distance) and course.split(e.s) and course.branch(e.s,e.x)!=course.branch(game.distance,game.pilot.lateral): continue
		var gap: float = e.s-game.distance
		if e.kind==&"laser":
			if gap>0. and gap<Traffic.PREVIEW and not laser_visible:
				laser_visible = true
				laser_x = e.x
				laser_arming = e.sweep_time<0.
				laser_brake = game.wait_for_beam
			continue
		# During a jump the lower car's projected tag crosses the cockpit.
		# Keep beam warnings and terrain guidance independent of hull height.
		var separation:=absf(game.pilot.deck+game.pilot.air-e.deck-e.air)
		if gap<32. and separation>(2.04 if e.kind==&"hauler" else 1.36): continue
		if e.grid>=0 and gap< -1.:
			# Prioritize time to overlap on each flank independently. A fast
			# approach on one side must not erase the other side's warning.
			var closing:float=e.pace-game.speed
			if closing>0. and gap> -45.:
				var slot:=0 if e.x<game.pilot.lateral else 1
				var eta:=maxf(0.,-gap-4.)/closing
				var urgency:=(1.-smoothstep(.14,1.48,eta))*(1.-smoothstep(33.,45.,-gap))
				urgency*=smoothstep(.0,2.4,closing)
				if urgency>rear_strength[slot]:
					rear_strength[slot]=urgency
					rear_colors[slot]=e.livery
			continue
		if e.launched or (e.kind==&"racer" and (gap>50. or e.finish_time<INF)): continue
		if gap<.5 or gap>closest: continue
		closest = gap
		label = "RACER  %02d"%(e.grid+1) if e.grid>=0 else String(e.kind).to_upper()

func speed_mode() -> String:
	if not game.demo and game.phase==game.Phase.RUNNING:
		if game.braking: return "BRAKE"
		if not game.throttle: return "COAST" if game.speed>0. else ("READY" if game.boss() else "STOPPED")
	if stats.flow_left>0.: return "NEON OVERDRIVE"
	if stats.mode==&"manual": return "HYPERSPACE"
	if stats.mode==&"gate":
		if stats.burst_source==&"slam": return "SLAM BOOST"
		if stats.burst_source==&"pad": return "BOOST PAD"
		if stats.burst_source==&"tide": return "NEON TIDE"
		if stats.burst_source==&"sky": return "SKY CUT"
		if stats.burst_source==&"pulse": return "PULSE"
		return "GATE BURST"
	if game.pilot.launch_time>0.: return "DRIFT EXIT"
	return "SLIPSTREAM" if game.traffic.drafting else "CRUISE"

func refresh(speed: float, distance: float, elapsed: float, flash: float) -> void:
	var age := elapsed-region_start
	region_alpha = 0. if game.story.active else smoothstep(.12,.55,age)*(1.-smoothstep(1.94,2.67,age))
	var current_speed := roundi(speed*3.6)
	if current_speed==420 and speed<game.BASE_SPEED: current_speed=419
	var travel := floori(game.story.travel(distance) if game.story.active else distance)
	lens.set_shader_parameter("clock",elapsed)
	lens.set_shader_parameter("hit",stats.flash)
	lens.set_shader_parameter("hit_tint",impact_tint)
	lens.set_shader_parameter("scrape_side",scrape_side if game.pilot.graze_age>0. or game.pilot.rail_lock>0. or game.pilot.shards>0. else 0.)
	exit_ready=game.pilot.exit_cue(game.road.course,distance,speed)
	lens.set_shader_parameter("wind",game.camera.wind)
	lens.set_shader_parameter("sonic",game.pilot.sonic_wave/.36)
	lens.set_shader_parameter("launch",game.camera.launch*game.camera.shake_strength)
	lens.set_shader_parameter("hyper",smoothstep(155.,211.,speed))
	var cam:Camera3D=game.camera
	var sprint:float=game.camera.sprint
	lens.set_shader_parameter("sprint",sprint)
	if sprint>0.:
		# Project the direction of travel and the ship separately. A bend can
		# put the vanishing point well away from the centre of the screen.
		var viewport_size:=cam.get_viewport().get_visible_rect().size
		var road_axis:Basis=game.road.center.basis
		var travel_axis:Vector3=-road_axis.z+road_axis.x*(game.pilot.velocity/maxf(speed,1.))
		var focus:=cam.unproject_position(cam.global_position+travel_axis*100.)/viewport_size
		var hull:=cam.unproject_position(game.pilot.global_position+game.pilot.global_basis.y)/viewport_size
		lens.set_shader_parameter("motion_centres",Vector4(focus.x,focus.y,hull.x,hull.y))
	lens.set_shader_parameter("boost",smoothstep(38.,106.,speed))
	lens.set_shader_parameter("impact",flash)
	lens.set_shader_parameter("damage_side",-stats.damage_side)
	lens.set_shader_parameter("damage",smoothstep(1.,1.5,stats.immunity) if not stats.destroyed else 0.)
	lens.set_shader_parameter("charge",stats.charge_flash)
	lens.set_shader_parameter("surge",stats.intensity)
	_scan()
	kmh = current_speed
	meters = travel
	tier = 2 if stats.mode==&"manual" else int(game.traffic.drafting or stats.mode==&"gate" or game.pilot.launch_time>0.)
	speed_label = "%03d" % kmh
	queue_redraw()

func _slash(x: float, y: float, w: float, h: float, slant: float, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x,y),Vector2(x+w,y),Vector2(x+w+slant,y-h),Vector2(x+slant,y-h)]),tint)

func _show_keys() -> void:
	var left:=693.
	var keys:=["left_bank","gas","brake","right_bank","thrust"]
	for i in keys.size():
		var pressed:=Input.is_action_pressed(keys[i])
		var color:=GOLD if i==4 else (PINK if i==2 else AQUA)
		var w:=73. if i<4 else 185.
		_slash(left,1022.,w,57.,12.,color if pressed else Color(.012,.009,.04,.77))
		_slash(left,1022.,w,3.,.6,color if pressed else Color(SOFT,.54))
		left+=w+11.

func _lesson_hint() -> String:
	var story=game.story
	if not story.active or story.link or story.chapter!=0 or story.preview>0. or game.demo: return ""
	if game.profile.unlocked>1 or game.tower.attempts>0: return ""
	var s:float=game.distance
	if not game.departed:
		return "按住 RT 起步" if game.pad else "按住 W 起步"
	if s>=story.START+110. and s<story.START+510.:
		return "轻推左摇杆转向" if game.pad else "轻点 A / D 转向"
	if not Audio.radio_active() and s>=story.FIRST_CELLS-282. and s<story.FIRST_CELLS:
		return "接蓝钻补氮气"
	if not Audio.radio_active() and game.tower.response>0. and game.elapsed<=game.tower.response and stats.energy>0. and stats.mode!=&"manual":
		return "保持油门，点按 X 喷氮气" if game.pad else "保持油门，点按空格喷氮气"
	return ""

var route_map := preload("res://scripts/route_map.gd").new()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0.,size/Vector2(1920,1080))
	if game.check_id=="line_show":
		_show_keys()
		return
	# The lens is a separate child. Keep the road, wind and impact visible
	# through a finish, without a second set of instruments behind the result.
	if game.phase!=game.Phase.RUNNING: return
	draw_set_transform(Vector2(safe.x,safe.y))
	route_map.paint(self,game)
	if game.night.active(): _night()
	draw_set_transform(Vector2(safe.x,-safe.w))
	_instruments()
	draw_set_transform(Vector2(size.x-1920.-safe.z,-safe.w))
	if game.boss(): _interceptor()
	elif game.story.active: _race()
	draw_set_transform(Vector2((size.x-1920.)*.5,0.))
	_rear_warning()

func _night() -> void:
	var n=game.night
	var tone:Color=n.Route.TINT[n.race]
	if n.mode==5 and n.echo.second>=0.:
		var lap:float=(n.echo.distance-n.Route.ECHO_MID)/n.Route.REPEAT
		_rail(59.,316.,206.,n.progress,WHITE)
		_rail(59.,344.,206.,lap,PINK)
	elif n.progress>0.: _rail(62.,316.,201.,n.progress,WHITE if n.lit else tone)

func _rail(x:float,y:float,width:float,level:float,ink:Color) -> void:
	_slash(x-2.,y+2.,width+4.,11.,4.,Color(.016,.009,.06,.58))
	_slash(x,y,width,7.,3.,Color(WHITE,.22))
	var fill:=width*clampf(level,0.,1.)
	if fill>.5: _slash(x,y,fill,7.,3.,ink)

func _instruments() -> void:
	# Each full segment buys one tap. A partial segment still fires.
	var stride:=174. / BUS.NITRO_SEGMENTS
	for i in BUS.NITRO_SEGMENTS:
		_rail(65.+i*stride,1011.,stride-4.,stats.energy/BUS.NITRO_COST-i,AQUA.lerp(WHITE,stats.charge_flash*.6))
	for i in 3:
		var pos:=254.+18.*i
		var ink:=PINK if i<stats.shields else Color(WHITE,.22)
		if stats.immunity>0. and i==stats.shields: ink=Color(PINK,.5+.45*sin(game.elapsed*26.))
		_slash(pos-2.,1014.,16.,17.,6.,Color(.01,.005,.05,.52))
		_slash(pos,1012.,12.,13.,5.,ink)
	var p=game.pilot
	if p.bank_time>0. or p.launch_time>0.:
		for i in 3:
			var a:float=0. if i==0 else p.DRIFT_TIMES[i-1]
			var amount:float=smoothstep(a,p.DRIFT_TIMES[i],p.bank_time) if p.bank_time>0. else float(i<p.launch_tier)
			if amount>0.: _slash(69.+58.*i,995.,54.*amount,4.,2.,WHITE if exit_ready else p.DRIFT_COLORS[i])

func _race() -> void:
	var i:int=game.story.chapter
	var tone:Color=game.Book.COLORS[i]
	_rail(1662,1011,186,game.story.progress(game.distance),tone)
	if game.story.link:
		return
	var id:int=game.Book.CHALLENGERS[i]
	var rival=game.traffic.rivals[id]
	var mark:float=1662.+186.*game.story.progress(rival.s)
	_slash(mark-3.,1014.,4.,15.,5.,rival.livery.lightened(.35))

func _interceptor() -> void:
	var b=game.eclipse
	if b.age<b.INTRO: return
	_rail(1625,1011,224,b.hp_lag,GOLD)
	if b.hp>0: _slash(1625,1011,224.*b.hp/b.HP,7.,3.,PINK.lerp(WHITE,b.light*.85))
	for j in [1,2]: _slash(1623.+j*224./3.,1012.,4.,9.,3.,Color(.05,.02,.1))
	if b.salvage>=0.: return
	if b.finish:
		for i in 3: _slash(1630.+41.*i,977.,33.,7.,3.,AQUA if i<b.streak else DIM)
	elif b.armed:
		_rail(1630,977,119,clampf((b.period-b.beat)/2.25,0.,1.),AQUA)
		return
	# Only show a correction when the pilot is outside the target lane.
	var target:float=0.
	if not b.armed and not b.finish:
		if b.wave<0 or b.beat<=b.CONTACT or b.beat>=b.ring_time: return
		if b.attack==b.Attack.LOCK_ON and b.beat<b.CONTACT+.68: return
		target=b.gate_x
	var d:float=target-game.pilot.lateral
	if absf(d)>2.7:
		var dir:=signf(d)
		draw_set_transform(Vector2((size.x-1920.)*.5,0.))
		var tip:=Vector2(960.+dir*193.,824.)
		var v:=Vector2(13.*dir,0.)
		var a:=Vector2(0.,12.)
		var path:=PackedVector2Array([tip-v-a,tip,tip-v+a])
		draw_polyline(path,Color(.01,.01,.08,.72),9.,true)
		draw_polyline(path,AQUA,4.,true)

# Time to contact keeps warnings consistent at cruise, draft and overdrive.
func jump_window() -> float:
	var s:float=game.distance
	if game.speed<=0.:return INF
	if game.pilot.upper:
		for bar in game.road.HURDLES:
			var ahead:float=game.road.HIGH+bar-s
			if ahead>0.:return ahead/game.speed
	elif game.story.active and not game.story.link and game.story.chapter==1:
		for gap in game.road.GAPS:
			if gap>s:return (gap-s)/game.speed
	elif game.traffic.projection.w>.5 and game.traffic.projection.y>0.:
		return game.traffic.projection.y/game.speed
	return INF

func _rear_warning() -> void:
	if rear_strength==Vector2.ZERO: return
	var p=game.pilot
	var center:=_project(game.distance,p.lateral,p.deck+p.air+1.)
	var width:=clampf(75./game.camera.fov,.7,1.)
	for slot in 2:
		var strength:=rear_strength[slot]
		if strength<.05: continue
		var at:=center+Vector2((slot*2.-1.)*256.,104.+32.*(1.-strength))*width
		for i in 2:
			var tip:=at+Vector2(0.,float(i)*16.)
			var line:=PackedVector2Array([tip+Vector2(-17,9),tip,tip+Vector2(17,9)])
			draw_polyline(line,Color(.008,.007,.045,.84*strength),11.,true)
			draw_polyline(line,Color(rear_colors[slot].lightened(.23),strength*(1.-.33*i)),5.,true)
