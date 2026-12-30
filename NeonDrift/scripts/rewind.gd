extends RefCounted
## A short, race-local history. Never rewind user preferences or saved results.
const INTERVAL := .125
const SECONDS := 3.
const RUN_FIELDS := [&"distance",&"elapsed",&"world_time",&"speed",&"departed",&"sector",
	&"start_grace",&"start_boost",&"start_armed",&"missed_jump",&"missed_lane"]
var history: Array[Dictionary] = []
var schemas := {}
var feedback := 0.
var seconds_back := 0.

func clear() -> void:
	history.clear()
	feedback = 0.

# Keep scalar simulation fields only. Scene nodes, meshes and pooled actors stay
# allocated. Capture mutable collections separately where they affect play.
func _fields(obj:Object) -> Array:
	var script:Script = obj.get_script()
	if not schemas.has(script):
		var names := []
		for field in script.get_script_property_list():
			if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.type in [
				TYPE_BOOL,TYPE_FLOAT,TYPE_INT,TYPE_VECTOR2,TYPE_VECTOR3,TYPE_VECTOR4,
				TYPE_STRING_NAME,TYPE_STRING,TYPE_COLOR]:
				names.append(field.name)
		schemas[script] = names
	return schemas[script]

func _read(obj:Object,fields:Array) -> Array:
	var values := []
	for key in fields: values.append(obj.get(key))
	return values

func _write(obj:Object,fields:Array,values:Array) -> void:
	for i in fields.size(): obj.set(fields[i],values[i])

func capture(g,dt:float) -> void:
	feedback = maxf(0.,feedback-dt)
	if not history.is_empty() and g.elapsed-history.back().at<INTERVAL: return
	var traffic = g.traffic
	var state := {}
	for obj in [g.arcade,g.pilot,g.camera,g.flight,g.events,g.events.carrier,g.events.works,
			g.night,g.night.echo,g.eclipse,g.score,traffic,g.tower]:
		state[obj] = _read(obj,_fields(obj))
	var actors := []
	for e in traffic.actors:
		if not e.active and e.grid<0: continue
		var variant:int = g.road.shapes.find(e.wall.collider.shape) if e.active and e.kind==&"wall" else -1
		actors.append([e,_read(e,_fields(e)),variant,e.wall.yaw if variant>=0 else 0.])
	var items := []
	for p in traffic.items:
		if p.active: items.append([p,p.kind,p.s,p.x])
	var cells := []
	for cell in g.road.sky_cells: cells.append(cell.visible)
	history.append({"at":g.elapsed,"run":_read(g,RUN_FIELDS),"state":state,"actors":actors,
		"items":items,"cells":cells,"rng":traffic.rng.state,"schedule":g.events.schedule.duplicate(),
		"event":g.events.active,"draft":traffic.draft_source,"pilot":g.pilot.transform,
		"shell":g.pilot.shell.transform,"view":g.camera.transform,"fov":g.camera.fov,
		"music":Audio.dominant_deck().get_playback_position(),"stars":g.story.stars,
		"memory":g.tower.memory.duplicate(true),"heard":g.tower.heard.duplicate(),
		"trip":g.tower.trip.current.duplicate(true),"echo_size":g.night.echo.ticks.size()})
	while history.size()>1 and history[1].at<=g.elapsed-SECONDS: history.pop_front()

func restore(g) -> void:
	if history.is_empty() or g.elapsed-history[0].at<.2: return
	var snap:Dictionary = history.front()
	seconds_back = g.elapsed-snap.at
	history.clear()
	feedback = .85
	Engine.time_scale = 1.
	g.controls.release_all()
	g.queued_side = 0.
	g.tap_side = 0.
	g.impact_age = 0.
	g.wreck_time = 0.
	_write(g,RUN_FIELDS,snap.run)
	for obj in snap.state: _write(obj,_fields(obj),snap.state[obj])
	g.tower.memory = snap.memory
	g.tower.heard = snap.heard
	g.tower.trip.current = snap.trip
	g.story.stars = snap.stars
	g.events.schedule = snap.schedule
	g.events.active = snap.event
	if g.night.echo.ticks.size()>snap.echo_size:
		g.night.echo.ticks.resize(snap.echo_size)
		g.night.echo.poses.resize(snap.echo_size)
	var road = g.road
	var t = g.traffic
	road.reset(road.course.seed_value,g.distance)
	for i in snap.cells.size(): road.sky_cells[i].visible = snap.cells[i]
	t.rng.state = snap.rng
	t.route.generated = -1
	t.draft_source = snap.draft
	for pieces in t.wrecks: pieces.hide()
	for e in t.actors: t._retire(e)
	for row in snap.actors:
		var e = row[0]
		_write(e,_fields(e),row[1])
		if not e.active: continue
		e.ramp.visible = e.ramp_truck
		e.slider.visible = e.kind==&"laser"
		e.shell.visible = e.kind!=&"wall"
		e.lamp.hide()
		e.alarm.hide()
		e.low.hide()
		if e.kind==&"wall":
			if row[2]>=0: road.place_wall(e.wall,e.s,e.x,row[2],row[3])
		elif e.grid<0:
			e.shell.mesh = t.art.designs[e.kind]
			e.shell.transform = Transform3D.IDENTITY
	for p in t.items:
		p.active = false
		p.mesh.hide()
	for row in snap.items:
		var p = row[0]
		p.active = true
		p.kind = row[1]
		p.s = row[2]
		p.x = row[3]
		p.mesh.mesh = t.art.designs[p.kind]
	var pilot = g.pilot
	pilot.transform = snap.pilot
	pilot.shell.transform = snap.shell
	pilot.ribbons.show()
	pilot.debris.visible_instance_count = 0
	road.advance(g.distance,g.world_time,pilot.lateral,pilot.power,pilot.deck+pilot.air)
	t._update_visuals(g.distance,g.elapsed)
	g.camera.transform = snap.view
	g.camera.fov = snap.fov
	g.hud.reset_feedback()
	g._enter(g.Phase.RUNNING)
	g.ui.open(&"")
	Audio.silence()
	Audio.music(g.story.music() if g.story.active else &"coast",.08,1.,snap.music)
	Audio.start_motors()
	g.score.previous = -1.
	g._update_display()
