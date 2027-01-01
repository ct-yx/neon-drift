extends Node3D
const Track = preload("res://scripts/track.gd")
const Arcade = preload("res://scripts/arcade.gd")
const Director = preload("res://scripts/director.gd")
var departure_reply:=""
var arcade := Arcade.new()
var spectacle := preload("res://scripts/spectacle.gd").new()
var flight:=preload("res://scripts/flight.gd").new()
var night:=preload("res://scripts/night.gd").new()
var events:=preload("res://scripts/road_events.gd").new()
@onready var traffic: Director = $Highway/Director
var demo_boost := false
var wait_for_beam := false
var beam_line := 0.
const BASE_SPEED := 420./3.6
const DRAFT_SPEED := 520./3.6
const DOUBLE_TAP := .235
var tap_side := 0.
var tap_time := -1.
var queued_side := 0.
var dash_double_tap := false
var throttle := false
var braking := false
var departed := false
var pause_music := 0.
const TOP_SPEED := BASE_SPEED
const SLOW_MO := .24
enum Phase { INTRO, ATTRACT, COUNTDOWN, RUNNING, PAUSED, CRASH, RESULTS, CROSS, ENDING, GRID, STANDINGS }
const Book = preload("res://scripts/story.gd")
var story := Book.new()
var tower := preload("res://scripts/tower.gd").new()
var eclipse := preload("res://scripts/eclipse.gd").new()
var attempts := 0
var morning := false

func boss() -> bool:
	return story.active and story.chapter==4

func radio(id:int) -> void:
	tower.story_cue(id)
var vistas := preload("res://scripts/journey_art.gd").new()
var lighting := preload("res://scripts/lighting.gd").new()
var world_time := 0.
const Profile = preload("res://scripts/profile.gd")
var profile := Profile.new()
const WebDisplay := preload("res://scripts/web_display.gd")
var web_display: WebDisplay
var fullscreen_callback: JavaScriptObject
var encore := preload("res://scripts/encore.gd").new()
var count_ticks := 0
const START_WINDOW := 18
var start_armed := false
var start_grace := 0
var start_boost := 0.
var new_record := false
signal phase_changed(state: Phase)
@onready var ui := $Instruments/Interface
signal crashed(distance: float)
signal restarted
signal sector_changed(index: int)
var sector := -1

@onready var sky := $Skyline
var score := preload("res://scripts/dynamic_score.gd").new()
var halo := preload("res://scripts/halo.gd").new()
@onready var road := $Highway
@onready var pilot := $Pilot
@onready var camera := $Chase
@onready var hud := $Instruments/HUD

const ROUTE_SEED := 63238
var phase := Phase.ATTRACT
var distance := 0.0
var elapsed := 0.0
var speed := BASE_SPEED
var impact_age := 0.0
var wreck_time := 0.0
var missed_jump := false
var missed_lane := 0.
var demo := false
const RandomDriver = preload("res://scripts/random_driver.gd")
var observer:RandomDriver
var film_auto := false
var pad := false
var rewind := preload("res://scripts/rewind.gd").new()
var controls := preload("res://scripts/driving_controls.gd").new()
var video: VideoStreamPlayer
var check_id := ""
var drive_usec := 0
var planned := -1
var target := 0.0

var packs: JavaScriptObject
var loading_stage := false

func ensure_race(race:int, grid:=Callable(), arrival:=true, endless:=false) -> bool:
	if not packs: return true
	if loading_stage: return false
	var i := race/2
	var song:StringName = Book.MUSIC[i] if race%2==0 else Book.LINK_MUSIC[i]
	var songs := [song]
	if song==&"boss": songs.append(&"ending")
	# Gallery previews call the normal entry point again after preparing the pack.
	if packs.state=="preparing": return true
	var music_ready:bool = halo.maps.has(songs.back())
	var need_voices:bool = arrival and not Audio.deferred_lines.is_empty()
	var resident:bool = music_ready and not need_voices
	if resident and not arrival: return true
	loading_stage = true
	controls.release_all()
	var label := "赛段 %02d   /   %s" % [race+1,"城市赛" if race%2==0 else "城际赛"]
	var ink:Color = Book.COLORS[i] if race%2==0 else Color("58f7ff")
	var stage_name:String = Book.NAMES[i] if race%2==0 else Book.LINKS[i]
	if endless:
		label = "ENDLESS"
		stage_name = "无尽模式"
	packs.open(String(song),stage_name,label,"#"+ink.to_html(false),resident,need_voices,music_ready)
	# Let the shutter cover the old scene even for a memory hit.
	await get_tree().create_timer(.34,true,false,true).timeout
	var show_grid:bool = grid.is_valid() and packs.state!="idle"
	if show_grid:
		grid.call()
		ui.open(&"")
		get_window().disable_3d = false
		_grid_shot(-Book.GRID_SECONDS)
	if arrival and packs.state!="idle" and race>=4 and not primed_stages.has(race):
		get_window().disable_3d=false
		await _prime_stage(race)
		if packs.state=="idle":
			loading_stage=false
			if show_grid: chapter_select()
			return false
	if show_grid: packs.reveal()
	var began := Time.get_ticks_msec()
	while packs.state!="idle":
		await get_tree().process_frame
		if show_grid:
			# Let the original camera sweep breathe until the pack is mounted.
			var t := (Time.get_ticks_msec()-began)*.001
			_grid_shot(-Book.GRID_SECONDS*exp(-t*1.6))
			camera.position += camera.basis.x*sin(t*.85)*.55
			pilot.animate(t,.0,0.,0.)
		if packs.state!="ready": continue
		var ok := true
		if need_voices:
			ok = ProjectSettings.load_resource_pack(str(packs.voicePath),false) and Audio.load_race_voices()
			need_voices = not ok
		if ok and not music_ready:
			ok = ProjectSettings.load_resource_pack(str(packs.path),false)
			for item in songs:
				ok = ok and Audio.load_song(item) and halo.load_map(item)
		if ok:
			if arrival:
				packs.prepare()
				await RenderingServer.frame_post_draw
				await get_tree().process_frame
			else: packs.close()
			loading_stage = false
			return true
		packs.fail("资源读取失败，请重试")
	loading_stage = false
	if show_grid: chapter_select()
	return false

func _ready() -> void:
	if OS.has_feature("web") and JavaScriptBridge.eval("!!window.hasRacePacks"):
		packs = JavaScriptBridge.get_interface("racePack")
		JavaScriptBridge.get_interface("window").neonStage("创建场景")
	var args := OS.get_cmdline_args()+OS.get_cmdline_user_args()
	demo = args.has("--demo")
	_bind("left_bank",[KEY_A,KEY_LEFT],JOY_BUTTON_DPAD_LEFT,JOY_AXIS_LEFT_X,-1.)
	_bind("right_bank",[KEY_D,KEY_RIGHT],JOY_BUTTON_DPAD_RIGHT,JOY_AXIS_LEFT_X,1.)
	_bind("gas",[KEY_W],JOY_BUTTON_A,JOY_AXIS_TRIGGER_RIGHT,1.)
	_bind("brake",[KEY_S],JOY_BUTTON_B,JOY_AXIS_TRIGGER_LEFT,1.)
	_bind("thrust",[KEY_SPACE],JOY_BUTTON_X)
	_bind("shift_side",[],JOY_BUTTON_RIGHT_SHOULDER)
	_bind("restart",[KEY_R],JOY_BUTTON_A)
	_bind("exit_run",[KEY_Q],-1)
	_bind("pause_run",[KEY_ESCAPE],JOY_BUTTON_START)
	_bind("screen_mode",[KEY_F11],-1 if OS.has_feature("web") else JOY_BUTTON_BACK)
	get_window().close_requested.connect(_close)
	hud.connect_game(self)
	ui.setup(self)
	$Instruments.add_child(controls)
	controls.setup(self)
	arcade.event.connect(_sound)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--check="):
			profile.path = "user://test_profile.json"
			check_id = argument.trim_prefix("--check=")
	Audio.auditing = check_id in ["audio","export_smoke","movie_flow"]
	vistas.name = "Journey"
	road.add_child(vistas)
	vistas.setup(road,ui._art("holograms.png"))
	road.add_child(spectacle)
	spectacle.setup(self)
	road.add_child(events)
	events.setup(self)
	vistas.summit.build(vistas.panels,events.horizons.sea.get_shader_parameter("density"))
	road.add_child(flight)
	flight.setup(self)
	road.add_child(night)
	night.setup(self)
	lighting.name = "Illumination"
	add_child(lighting)
	lighting.setup(self)
	add_child(eclipse)
	eclipse.setup(self)
	if args.has("--observe") and check_id.is_empty():
		observer = RandomDriver.new()
		profile.path = "user://observer.json"
		profile.session_only = true
		restarted.connect(observer.begin_stage.bind(self))
		arcade.event.connect(observer.event)
		Audio.cue.connect(observer.cue)
	Audio.preview_contact.connect(ui.preview_contact)
	profile.load_data()
	if OS.has_feature("web"):
		web_display = WebDisplay.new()
		web_display.setup(get_window(),lighting)
		get_window().size_changed.connect(_layout_web,CONNECT_DEFERRED)
		_layout_web()
		fps_window = JavaScriptBridge.get_interface("window")
		RenderingServer.frame_post_draw.connect(_on_drawn)
		fullscreen_callback = JavaScriptBridge.create_callback(_sync_fullscreen)
		JavaScriptBridge.get_interface("document").addEventListener("fullscreenchange",fullscreen_callback)
		_sync_fullscreen([])
	_apply_settings()
	halo.bind(sky.layers,road,vistas.river)
	halo.targets.append(night.art.music.synth)
	if DisplayServer.get_name()!="headless":
		if not web_display: DisplayServer.set_icon(ui._art("icon_256.png").get_image())
		if packs: fps_window.neonStage("预热光影")
		_prime_rendering()
		if packs: fps_window.neonStage("进入首页")
	var n := args.find("--chapter")
	film_auto = demo and check_id in ["solar_release","solar_smoke"]
	# The isolated parking shortcut normally launches straight onto the grid.
	if observer:
		begin_story(0)
	elif film_auto or (args.has("--park-radio") and not demo and check_id.is_empty() and encore.start(profile)):
		_intro()
	elif args.has("--gallery"):
		home()
		ui.gallery.browse(ui,0)
	elif args.has("--spotlight"):
		var idx:=args.find("--spotlight")+1
		var race:=clampi(int(args[idx]),1,9)-1 if idx<args.size() else 0
		spotlight(race,demo,args.has("--full"))
	elif args.has("--express"):
		var idx:=args.find("--express")+1
		var which:=clampi(int(args[idx]),1,4)-1 if idx<args.size() else 0
		begin_express(which,demo)
	elif args.has("--fracture"): begin_story(1,false,14516.)
	elif args.has("--bridge-ramp"): begin_story(1,demo,13700. if not args.has("--second") else 17300.)
	elif args.has("--zenith"): begin_story(3,false,33005.)
	elif args.has("--relay"): begin_story(3,false,33005.)
	elif args.has("--spires"): begin_story(0,false,7540.)
	elif args.has("--aurora"): begin_story(0,false,5390.)
	elif args.has("--current"): begin_story(0,false,Book.CURRENT_PREVIEW)
	elif args.has("--omen"): begin_story(2,false,22755.)
	elif args.has("--switch"):
		begin_story(1,false,14500.)
	elif args.has("--freighter"):
		begin_story(3,false,32980.)
	elif args.has("--induction"):
		begin_story(2,false,27980.)
	elif args.has("--outage"):
		begin_story(2,false,21305.)
	elif args.has("--skyway"):
		begin_story(3,false,Book.SKYWAY_PREVIEW)
	elif args.has("--jialing"):
		begin_story(3,false,Book.RIVER_PREVIEW)
	elif args.has("--atrium") or args.has("--viaduct"):
		if args.has("--atrium"): begin_story(0,false,Book.COURT_PREVIEW)
		else: begin_story(1,false,Book.LIFT_PREVIEW)
	elif args.has("--endless"):
		start_run()
	elif args.has("--story") or n>=0:
		var ch := 1
		if n>=0 and n+1<args.size(): ch = clampi(int(args[n+1]),1,Book.COUNT)
		begin_story(ch-1,demo)
	elif demo:
		_enter(Phase.RUNNING)
		ui.open(&"")
		reset_run()
		Audio.music(&"coast",.25)
		Audio.start_motors()
	elif check_id.is_empty() or check_id.begins_with("intro_") or check_id in ["movie_flow","export_smoke"]:
		if check_id.is_empty():
			var date:Dictionary = profile.listening_date
			if packs and not date.is_empty() and profile.settings.voice and profile.settings.master>0 and profile.settings.music>0 and encore.line_for(date.agreed,encore.local_stamp())!=&"":
				await ensure_race(Book.MUSIC.find(StringName(date.song))*2,Callable(),false)
			encore.start(profile)
		if web_display and check_id.is_empty() and not encore.active and controls.guide.completed(profile):
			home()
		else:
			_intro()
	else: home()
	print("NEON DRIFT | ", Phase.keys()[phase], " | ",get_viewport().get_visible_rect().size,
		" | ",RenderingServer.get_current_rendering_method())
	if not check_id.is_empty():
		var suite := "hyper" if check_id.begins_with("hyper") else "run"
		if check_id in ["flow","tour","pages","storage","settings_read","close","fullscreen","movie_flow","export_smoke"] or check_id.begins_with("intro_"):
			suite = "flow"
		if check_id in ["audio","meters"]: suite = "sound"
		if check_id.begins_with("story") or check_id=="rain": suite = "story"
		if check_id.begins_with("solar"): suite = "solar"
		if check_id.begins_with("line_"): suite = "line"
		if check_id.begins_with("switch_"): suite = "switch"
		if check_id.begins_with("vista_"): suite = "vista"
		if check_id in ["tower","tower_take","tower_film"]: suite = "tower"
		if check_id in ["temper","temper_demo","blink_demo","walkout_demo"]: suite = "temper"
		if check_id.begins_with("race_"): suite = "race"
		if check_id in ["menu_radio","menu_demo","air_demo"]: suite = "menu_radio"
		if check_id in ["dawn_finish","dawn_return","dawn_done","dawn_edges"]: suite = "missed_dawn"
		if check_id in ["lap_checks","lap_clear","lap_demo"]: suite = "next_lap"
		if check_id in ["drive_banter","drive_demo"]: suite = "drive_banter"
		if check_id in ["impact_road","impact_radio"]: suite = "impact_radio"
		if check_id=="scene_radio": suite="scene_radio"
		if check_id=="drive_routes": suite = "drive_routes"
		if check_id.begins_with("art_"): suite = "art"
		var check = load("res://tests/%s_checks.gd"%suite).new()
		check.mode = check_id
		add_child(check)

func _prime_rendering() -> void:
	# Compile the first tunnel, barrier, beam and gate draws before the first
	# presented frame. Borrow pool entries without advancing time or scoring.
	hud.hide()
	ui.hide()
	road.reset(ROUTE_SEED)
	road.advance(965.,0.,0.,0.)
	camera.follow(road.course,965.,0.,0.,0.,0.)
	sky.advance(965.,0.,camera.reference_fov,road.course,road.center)
	var wall = road.barriers[0]
	road.place_wall(wall,989.,-4.2,0,0.)
	wall.body.show()
	var laser = traffic.actors[0]
	laser.root.transform = road.course.frame(981.)
	laser.root.show()
	laser.slider.show()
	# The departing Racer uses an alpha variant even though its hull is opaque.
	var racer = traffic.racer
	racer.shell.mesh = traffic.art.GRID[racer.grid]
	racer.shell.transparency = .45
	racer.root.transform = road.course.frame(980.,4.2)
	racer.root.show()
	var gate = traffic.items[0]
	gate.mesh.mesh = traffic.art.designs[&"gate"]
	gate.mesh.transform = road.course.frame(974.)
	gate.mesh.show()
	for part: Node3D in [camera,road,laser.beam,racer.shell,gate.mesh,gate.veil,wall.panel]:
		part.force_update_transform()
	vistas.prime()
	if web_display: _prime_web_effects()
	else: RenderingServer.force_draw(false,0.)
	vistas.reset_view()
	racer.shell.transparency = 0.
	racer.root.hide()
	laser.root.hide()
	gate.mesh.hide()
	road.reset(ROUTE_SEED)
	camera.follow(road.course,0.,0.,0.,0.,0.)
	sky.advance(0.,0.,camera.reference_fov,road.course,road.center)

# Draw the first-use effects before the audio clock starts. A single tiny
# surface per shader is enough to request both WebGL lighting variants.
var primed_stages := {}

func _prime_stage(race:int) -> void:
	# WebGL specializes each of these materials by local light count.
	# Reuse one sample per material so instance uniforms stay within WebGL limits.
	var probes := Node3D.new()
	camera.add_child(probes)
	probes.position = Vector3(0.,0.,-3.)
	var shaders := [preload("res://shaders/night_music.gdshader"),
		preload("res://shaders/induction.gdshader"),preload("res://shaders/inductor.gdshader"),
		preload("res://shaders/airliner.gdshader"),preload("res://shaders/delivery.gdshader"),
		preload("res://shaders/night_shatter.gdshader"),preload("res://shaders/night_fire.gdshader")]
	match race:
		5: shaders=[preload("res://shaders/night_gem.gdshader"),preload("res://shaders/night_clone.gdshader"),preload("res://shaders/night_echo.gdshader")]
		6: shaders=[preload("res://shaders/night_wave.gdshader"),preload("res://shaders/night_medusa.gdshader"),preload("res://shaders/night_waterfront.gdshader"),preload("res://shaders/night_rock.gdshader")]
		7,8: shaders=[preload("res://shaders/night_comet.gdshader"),preload("res://shaders/relay_jet.gdshader"),preload("res://shaders/relay_wake.gdshader"),preload("res://shaders/night_echo.gdshader"),preload("res://shaders/night_rock.gdshader")]
	# Rear traffic, road and rails acquire new light-count variants at speed.
	shaders.append_array([preload("res://shaders/paint.gdshader"),preload("res://shaders/fleet.gdshader"),
		preload("res://shaders/road.gdshader"),preload("res://shaders/structure.gdshader")])
	if race>=6: shaders.append_array([preload("res://shaders/night_bolt.gdshader"),preload("res://shaders/night_fire.gdshader")])
	for row in shaders.size():
		var quad := QuadMesh.new()
		quad.size = Vector2(.11,.11)
		var shader:Shader=shaders[row]
		quad.material = preload("res://scripts/geometry.gd").paint(shader)
		var probe:GeometryInstance3D
		if shader.resource_path.get_file().get_basename() in ["night_fire","night_bolt","night_medusa","night_waterfront","night_comet","night_echo","relay_jet","relay_wake"]:
			var batch:=MultiMesh.new()
			batch.transform_format=MultiMesh.TRANSFORM_3D
			batch.use_custom_data=true
			batch.mesh=quad
			batch.instance_count=1
			batch.set_instance_transform(0,Transform3D.IDENTITY)
			batch.set_instance_custom_data(0,Color.WHITE)
			var group:=MultiMeshInstance3D.new()
			group.multimesh=batch
			probe=group
		else:
			var single:=MeshInstance3D.new()
			single.mesh=quad
			probe=single
		probe.layers = 1<<19
		probe.position.x = (row-(shaders.size()-1)*.5)*.14
		probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		probes.add_child(probe)
	for i in 9:
		if i>0:
			var light := OmniLight3D.new()
			light.light_cull_mask = 1<<19
			light.omni_range = 2.
			probes.add_child(light)
		packs.warmup()
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		if packs.state=="idle":
			probes.free()
			return
	probes.free()
	packs.warmup()
	primed_stages[race] = true

func _prime_web_effects() -> void:
	var probes := Node3D.new()
	camera.add_child(probes)
	probes.position = Vector3(0.,0.,-6.)
	var quad := QuadMesh.new()
	quad.size = Vector2(.08,.08)
	for shader in [preload("res://shaders/stage_light.gdshader"),
			preload("res://shaders/slipstream.gdshader"),preload("res://shaders/impact_spark.gdshader"),
			preload("res://shaders/night_coat.gdshader"),preload("res://shaders/night_core.gdshader"),
			preload("res://shaders/crystal.gdshader"),preload("res://shaders/sky_deck.gdshader"),
			preload("res://shaders/launch_surface.gdshader")]:
		var probe := MeshInstance3D.new()
		probe.mesh = quad
		probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		probe.material_override = preload("res://scripts/geometry.gd").paint(shader)
		probes.add_child(probe)
		probe.force_update_transform()
	RenderingServer.force_draw(false,0.)
	var light := OmniLight3D.new()
	light.omni_range = 45.
	probes.add_child(light)
	light.force_update_transform()
	RenderingServer.force_draw(false,0.)
	probes.free()

func _intro() -> void:
	_enter(Phase.INTRO)
	ui.open(&"intro")
	if not encore.active: Audio.music(&"menu",.12,.52)
	video = VideoStreamPlayer.new()
	video.name = "Cinematic"
	video.expand = true
	video.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	video.show_behind_parent = true
	ui.add_child(video)
	video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	const MOVIE := "res://assets/video/intro_cinematic.ogv"
	if ResourceLoader.exists(MOVIE):
		video.stream = load(MOVIE)
	else:
		var film := VideoStreamTheora.new()
		film.file = MOVIE
		video.stream = film
	video.finished.connect(_finish_intro)
	video.play()

func _finish_intro() -> void:
	if phase!=Phase.INTRO: return
	print("INTRO end ",ui.age,"s decoded ",video.stream_position,"s size ",video.size)
	video.stop()
	video.stream = null
	video.queue_free()
	video = null
	home()

func _close() -> void:
	get_tree().quit()

func _bind(action: StringName, keys: Array, button: int, axis := -1, direction := 1.) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action,.14)
	for code in keys:
		var key := InputEventKey.new()
		key.physical_keycode = code
		InputMap.action_add_event(action,key)
	if button>=0:
		var joy := InputEventJoypadButton.new()
		joy.button_index = button
		InputMap.action_add_event(action,joy)
	if axis >= 0:
		var stick := InputEventJoypadMotion.new()
		stick.axis = axis
		stick.axis_value = direction
		InputMap.action_add_event(action,stick)

func _input(event: InputEvent) -> void:
	if loading_stage:
		if event is InputEventJoypadButton and event.pressed:
			if event.button_index==JOY_BUTTON_B: packs.cancel()
			elif event.button_index==JOY_BUTTON_A and packs.state=="failed": packs.retry()
		return
	if check_id=="line_show" and not event.has_meta("replay"):
		if event.is_action_pressed("pause_run"): _close()
		return
	if event is InputEventKey and event.keycode==KEY_F8 and event.pressed and not event.echo:
		halo.enabled = not halo.enabled
		print("HALO F8 ",halo.enabled)
		return
	if observer and not event is InputEventAction:
		if event.is_action_pressed("pause_run") or event.is_action_pressed("exit_run"): _close()
		elif event.is_action_pressed("screen_mode"): change_option(4,int(not profile.settings.fullscreen))
		return
	# Keep desktop input out of deterministic MovieWriter / benchmark runs.
	if (check_id.begins_with("solar") or check_id.begins_with("story") or check_id=="rain" or check_id in ["meters","movie_flow","drive_demo","drive_routes","impact_road","impact_radio","drive_banter","menu_demo","air_demo","dawn_return","dawn_finish","trace","profile","export_smoke","line_river","line_film"]) and not event.has_meta("replay"): return
	if controls.handle(event): return
	route_input(event)

func route_input(event: InputEvent) -> void:
	var move := event is InputEventJoypadMotion
	var key := event is InputEventKey
	var button := event is InputEventJoypadButton
	if event is InputEventKey and event.echo: return
	var press := event.is_pressed() and not move
	if key and press and not demo and phase in [Phase.RUNNING,Phase.CRASH] and not ui.gallery.opened:
		if event.physical_keycode==KEY_R or event.keycode==KEY_R:
			rewind.restore(self)
			return
	if phase==Phase.INTRO:
		if press and (key or button or event is InputEventMouseButton): _finish_intro()
		return
	if encore.active and phase==Phase.ATTRACT:
		if (press and (key or button or event is InputEventMouseButton)) or (move and absf(event.axis_value)>.56):
			encore.interrupt()
	if phase==Phase.ENDING:
		if tower.answer_radio(event): return
		if eclipse.free_flight() and tower.tape_choice() and (event.is_action("left_bank") or event.is_action("right_bank")): return
		if press and (key or button or event is InputEventMouseButton) and eclipse.can_skip and eclipse.death>=eclipse.DRIFT:
			_summary()
		return
	if boss() and phase==Phase.RUNNING and eclipse.replay_intro and eclipse.age<eclipse.INTRO and press and (key or button or event is InputEventMouseButton) and not event.is_action_pressed("pause_run"):
		eclipse.skip_intro()
		return
	if phase==Phase.ATTRACT and ui.page==&"demo":
		if press or (move and absf(event.axis_value)>.65):
			ui.open(&"menu")
		return
	if phase==Phase.RUNNING and tower.temper.active and not demo:
		tower.temper.press(event)
		if event.is_action("thrust") or event.is_action("left_bank") or event.is_action("right_bank"): return
	# A lift and re-press can land between two physics samples.
	if phase==Phase.RUNNING and not demo and event.is_action_released("gas") and not Input.is_action_pressed("gas") and not Input.is_action_pressed("brake"):
		tower.banter.gas_released()
	if not demo and event.is_action_pressed("thrust") and not Input.is_action_pressed("brake"):
		if phase==Phase.COUNTDOWN and count_ticks<=START_WINDOW:
			start_armed=true
			return
		if phase==Phase.RUNNING and start_grace>0:
			_start_nitro()
			return
		if phase==Phase.RUNNING and start_boost>0.: return
	if not demo and press and (phase==Phase.COUNTDOWN or (phase==Phase.RUNNING and speed<.5)):
		if not Input.is_action_pressed("gas") or Input.is_action_pressed("brake"):
			pilot.idle_press(event)
	if phase==Phase.RUNNING and not demo and press:
		if speed<.5: tower.parked.press(event)
		# Accept a complete tap between physics frames, even during hitstop.
		if event.is_action_pressed("thrust") and Input.is_action_pressed("gas") and not Input.is_action_pressed("brake"):
			tower.banter.thrust_pressed()
			var ignited:=arcade.tap_nitro()
			tower.temper.nitro(self)
			night.tap(ignited)
		if key and event.physical_keycode in [KEY_A,KEY_D]:
			tap_direction(-1. if event.physical_keycode==KEY_A else 1.)
	if event.is_action_pressed("screen_mode"):
		ui.idle = 0.
		change_option(4,int(not profile.settings.fullscreen))
		return
	if phase in [Phase.GRID,Phase.COUNTDOWN] and (event.is_action_pressed("pause_run") or (button and press and event.button_index==JOY_BUTTON_B)):
		if ui.gallery.playing:ui.gallery.return_to_book(ui)
		else:home()
		return
	if event.is_action_pressed("exit_run") and phase!=Phase.RUNNING:
		get_tree().quit()
	elif ui.is_panel():
		ui.handle(event)
	elif event.is_action_pressed("pause_run"):
		if demo: home()
		elif phase==Phase.RUNNING: pause_run()

func tap_direction(side: float) -> void:
	if side==tap_side and world_time-tap_time<=DOUBLE_TAP:
		queued_side = side
		tap_side = 0.
	else:
		tap_side = side
		tap_time = world_time

func _sync_fullscreen(_args:Array) -> void:
	profile.settings.fullscreen = JavaScriptBridge.get_interface("document").fullscreenElement != null
	ui.queue_redraw()

func _apply_settings() -> void:
	if web_display: JavaScriptBridge.get_interface("window").neonFps(bool(profile.settings.show_fps))
	traffic.difficulty = profile.settings.difficulty
	controls.configure(profile.settings.controls)
	if not web_display: lighting.quality(profile.settings.quality in [1,2],profile.settings.quality==3)
	Audio.apply_settings(profile.settings)
	camera.shake_strength = [0.,.52,1.][profile.settings.shake]
	if web_display: web_display.configure(profile.settings.target_fps,profile.settings.resolution,profile.settings.quality)
	if not web_display and DisplayServer.get_name()!="headless":
		var requested := Window.MODE_FULLSCREEN if profile.settings.fullscreen else Window.MODE_WINDOWED
		if get_window().mode!=requested: get_window().mode = requested

func change_option(index: int, value: int) -> void:
	var key: String = Profile.OPTIONS[index]
	if web_display and key=="fullscreen":
		# Only fullscreenchange confirms a successful switch, including Escape.
		JavaScriptBridge.get_interface("window").neonFullscreen(bool(value))
		return
	var previous = profile.settings[key]
	if key=="voice" and ui.page==&"settings":
		value = ui.banter.voice_change(self,value)
	if key in ["fullscreen","voice"]: profile.settings[key] = bool(value)
	else: profile.settings[key] = clampi(value,0,Profile.OPTION_MAX.get(key,100))
	if ui.page==&"settings" and index<3:
		ui.banter.volume(key,previous,profile.settings[key])
	if index<3:
		Audio.apply_settings(profile.settings)
		if ui.drag>=0: return
	else:
		_apply_settings()
	save_options()

func save_options() -> void:
	if ui.gallery.playing:
		# A deliberate settings change survives. Do not commit the trial's
		# radio history, challenge draws or other progression along with it.
		var official:Profile=ui.gallery.campaign
		official.settings=profile.settings.duplicate()
		official.voice_tries=profile.voice_tries
		profile.save_ok=official.save()
	else:profile.save()

func _clear_controls() -> void:
	start_armed=false
	start_grace=0
	start_boost=0.
	pilot.reset_idle()
	Audio.idle_load=0.
	Audio.idle_burn=0.
	tap_side = 0.
	tap_time = -1.
	queued_side = 0.
	arcade.nitro_left = 0.
	for action in [&"left_bank",&"right_bank",&"thrust",&"gas",&"brake",&"shift_side"]:
		# Keep the physical pedal state through both ends of a chapter cut.
		# Otherwise a held W / S needs a second press after the next gate.
		if phase==Phase.CROSS and action in [&"gas",&"brake"]: continue
		Input.action_release(action)
	ui.axis_latch = Vector2.ZERO

func _stop_loops() -> void:
	Audio.stop_motors()

func _enter(next: Phase) -> void:
	phase = next
	Audio.attract = phase==Phase.ATTRACT
	hud.visible = phase in [Phase.RUNNING,Phase.CRASH,Phase.CROSS,Phase.STANDINGS]
	phase_changed.emit(phase)

func home() -> void:
	if ui.gallery.playing:
		profile=ui.gallery.campaign
		ui.gallery.campaign=null
	night.album.journey.clear()
	story.active = false
	story.link = false
	story.auto = false
	_stop_loops()
	_clear_controls()
	demo = true
	_enter(Phase.ATTRACT)
	reset_run()
	ui.open(&"menu")
	if web_display and check_id.is_empty(): web_display.start()
	if not encore.active: Audio.music(&"menu")
	controls.guide.present(controls)

func _finish_arrival() -> void:
	if not packs or packs.state!="preparing": return
	# Render the actual starting grid under the shutter before starting the music.
	get_window().disable_3d = false
	packs.progress(96)
	RenderingServer.force_draw(false,0.)
	packs.finish()

func start_run() -> void:
	if not story.active and not await ensure_race(1,Callable(),true,true): return
	_prepare_run()
	_launch_grid()

func _prepare_run() -> void:
	if encore.active: encore.stop()
	if not story.active and phase==Phase.ATTRACT: events.new_trip()
	_stop_loops()
	_clear_controls()
	demo = story.active and story.auto
	if not Audio.voice_enabled and not demo:
		ui.banter.new_race(phase==Phase.RESULTS and story.active)
	_enter(Phase.COUNTDOWN)
	if not story.active: tower.new_flight()
	reset_run()
	tower.begin(self)

func _launch_grid() -> void:
	# Only a shot starting mid-course bypasses the grid. A standalone
	# express run uses a preview flag for scoring but starts at the line.
	if story.mid_start():
		_finish_arrival()
		_stage_music(0.)
		_story_launch()
		ui.open(&"")
		return
	if story.active:
		_grid_shot(0.)
	if packs and packs.state=="preparing":
		ui.open(&"")
		_finish_arrival()
	if story.active: _stage_music(Book.COUNT_SECONDS)
	else: Audio.music(&"menu",1.2,.62)
	_countdown()

func _countdown() -> void:
	if phase!=Phase.COUNTDOWN: _enter(Phase.COUNTDOWN)
	speed = 0.
	count_ticks = Book.COUNT_SECONDS*60
	ui.open(&"count")
	Audio.play_once(&"countdown")

func _launch() -> void:
	if story.active:
		_story_launch()
	else:
		_enter(Phase.RUNNING)
		speed = BASE_SPEED if demo else 0.
		Audio.music(&"coast",1.2,1.,7.)
		Audio.start_motors()
	ui.open(&"go")
	Audio.play_once(&"go")
	if not demo and not Input.is_action_pressed("brake"):
		if start_armed: _start_nitro()
		else: start_grace=6
	start_armed=false

func _start_nitro() -> void:
	start_grace=0
	start_boost=1.2
	speed=maxf(speed,BASE_SPEED)

func pause_run() -> void:
	pause_music=Audio.dominant_deck().get_playback_position()
	_clear_controls()
	_enter(Phase.PAUSED)
	ui.open(&"pause")
	Audio.drive_paused(true)
	Audio.music(&"menu",1.2,.35)
	Audio.play_once(&"pause")

func resume_run() -> void:
	score.previous=-1.
	_clear_controls()
	_enter(Phase.RUNNING)
	ui.open(&"")
	Audio.drive_paused(false)
	Audio.music(story.music() if story.active else &"coast",.45,1.,pause_music)
	Audio.play_once(&"resume")

func _results() -> void:
	Engine.time_scale = 1.
	_clear_controls()
	new_record = false if story.active else profile.finish(arcade.score,distance,elapsed)
	_enter(Phase.RESULTS)
	ui.open(&"retry" if story.active else &"results")
	Audio.play_once(&"results_down")
	Audio.music(&"menu")

func _sound(kind: StringName, source: StringName, s: float, x: float, value: float) -> void:
	if phase==Phase.ATTRACT and kind in [&"damage",&"crash",&"scrape"]:
		ui.preview_contact()
	elif phase==Phase.RUNNING:
		if not Audio.voice_enabled and not demo: ui.banter.muted.event(kind,source)
		tower.event(kind,source,value)
		if kind==&"flow":Audio.play_once(&"resonate",2.)
		Audio.chain = arcade.chain
		var style:StringName=pilot.impact_style if source==&"kill" else &""
		Audio.on_event(kind,source,s,x,value,style,pilot.thrown.z if source==&"kill" else pilot.graze_side)

func reset_run(continuing:=false) -> void:
	rewind.clear()
	if not continuing: Audio.clear_scene()
	flight.reset()
	eclipse.reset()
	morning = phase==Phase.ATTRACT and profile.cleared
	vistas.reset_view()
	hud.lens.set_shader_parameter("rainfall",0.)
	hud.lens.set_shader_parameter("bolt",0.)
	road.asphalt.set_shader_parameter("wet",0.)
	road.asphalt.set_shader_parameter("bolt",0.)
	sky.storm(0.,0.,0.)
	Engine.time_scale = 1.0
	new_record = false
	elapsed = 0.
	distance = story.start_station() if story.active else (40200. if morning else 0.)
	if not continuing: world_time = 0.
	departed = demo and phase not in [Phase.GRID,Phase.COUNTDOWN]
	throttle = departed
	braking = false
	speed = BASE_SPEED if departed else 0.
	impact_age = 0.
	wreck_time = 0.
	missed_jump = false
	missed_lane = 0.
	planned = -1
	sector = -1
	target = 0.
	demo_boost = false
	wait_for_beam = false
	beam_line = 0.
	road.course.story = (story.active and not story.link) or morning
	road.course.link = story.chapter if story.link else -1
	if story.active: story.restore(arcade)
	else: arcade.reset()
	var city:=story.chapter if story.active and not story.link else (4 if morning else -1)
	var seed_value:int=Book.SEEDS[story.chapter]+31891 if story.link else ROUTE_SEED
	road.course.set_city(city)
	var music_route:=story.chapter*2+int(story.link) if story.active else (8 if morning else 0)
	sky.dusk.set_shader_parameter("halo_route",music_route)
	road.asphalt.set_shader_parameter("halo_route",music_route)
	events.reset(phase!=Phase.ATTRACT and not morning and not story.link,city,distance)
	road.reset(seed_value,distance)
	traffic.reset(arcade,seed_value,city,story.preview if story.mid_start() else 0.)
	if not departed: traffic.standing_start()
	hud.reset_feedback()
	pilot.reset()
	night.reset()
	pilot.basis = road.center.basis
	camera.hyper = 0.
	camera.sprint = 0.
	camera.nitro_zoom = 0.
	camera.wind = 0.
	camera.height = 0.
	camera.drift = 0.
	camera.launch=0.
	camera.flow_speed=0.
	for param in ["rhythm","breach"]: road.asphalt.set_shader_parameter(param,0.)
	road.asphalt.set_shader_parameter("slam",Vector4.ZERO)
	road.asphalt.set_shader_parameter("ramp_guide",Vector4.ZERO)
	road.deck_finish.set_shader_parameter("slam",Vector4.ZERO)
	road.asphalt.set_shader_parameter("laser",Vector4.ZERO)
	camera.follow(road.course,distance,0.,0.,_ratio(),0.)
	hud.demo = demo
	_update_display()
	restarted.emit()

func _ratio() -> float:
	return clampf((speed-32.)/(TOP_SPEED-32.),0.,1.)

func chapter_select() -> void:
	if ui.gallery.playing:
		ui.gallery.return_to_book(ui)
		return
	var at := story.chapter*2+int(story.link)
	home()
	ui.open(&"chapters",mini(at,profile.unlocked_races-1))

func begin_story(which: int, auto:=false, from_station:=0.,layout:=-1) -> void:
	_begin_stage(which*2,auto,from_station,layout)

func begin_express(which:int,auto:=false,from_station:=.01) -> void:
	_begin_stage(which*2+1,auto,from_station,-1)

func _begin_stage(race:int,auto:bool,station:float,layout:int) -> void:
	# Gallery snapshots and mid-course previews have no starting grid.
	var live_grid:bool = packs!=null and packs.state!="preparing" and station==0.
	var setup := _setup_stage.bind(race,auto,station,layout)
	if not await ensure_race(race,setup if live_grid else Callable()): return
	if not live_grid: setup.call()
	# Cancelling an unfinished download must never replace the previous save.
	if profile.resume_race()!=race: story.resume_or_save(self)
	_launch_grid()

func _setup_stage(race:int,auto:bool,station:float,layout:int) -> void:
	night.album.journey.clear()
	events.new_trip()
	if layout>=0: events.seed_id=layout
	attempts=0
	tower.new_flight()
	story.begin(race/2,auto,station)
	if race%2:
		story.preview_link=true
		story.enter(race/2,true)
	if profile.resume_race()==race: story.resume_or_save(self)
	_prepare_run()

func spotlight(race:int,auto:=false,full:=false) -> void:
	if not await ensure_race(race): return
	if not auto and not ui.gallery.playing:
		# A full grid trial also encounters the regular radio missions.
		# Let them play normally against a disposable copy of the profile.
		var trial:=Profile.new()
		trial.path=profile.path
		trial.load_data()
		trial.settings=profile.settings.duplicate()
		trial.voice_tries=profile.voice_tries
		trial.session_only=true
		ui.gallery.campaign=profile
		profile=trial
	var start:=Track.Night.START-110.
	if race==8: begin_story(4,auto,4.*Book.LENGTH)
	elif full and race%2==1:begin_express(race/2,auto)
	elif full:begin_story(race/2,auto,.01,431)
	elif race%2==1: begin_express(race/2,auto,start)
	else: begin_story(race/2,auto,(race/2)*Book.LENGTH+start,431)

func _stage_music(lead:float) -> void:
	# Keep one playback through the reveal, count and GO. The violet
	# chapter's laser clock expects the original musical downbeat at GO.
	var point:float = Book.LINK_IN_POINTS[story.chapter] if story.link else Book.IN_POINTS[story.chapter]
	Audio.music(story.music(),1.2,1.,maxf(0.,point-lead))
	Audio.pulse_offset=0.
	score.reset(story.chapter*2+int(story.link),story.music(),Audio.sounds[story.music()].get_length())

func _story_launch() -> void:
	_enter(Phase.RUNNING)
	# A preview can begin partway through a jump.
	departed = demo or road.course.open_gap(distance)
	speed = BASE_SPEED if departed else 0.
	_pedals()
	if demo:
		for rival in traffic.rivals:
			if rival.active: rival.pace = BASE_SPEED
	Audio.start_motors()
	Audio.weather = Book.storm(road.course.scenery(distance))
	if boss():
		eclipse.begin(attempts>0)
		attempts+=1
	print("EXPRESS " if story.link else "CHAPTER ",story.chapter+1," start ",distance," checkpoint ",story.total," shields ",arcade.shields," energy ",arcade.energy)

func _finish_chapter() -> void:
	_enter(Phase.CROSS)
	tower.complete()
	if traffic.player_finish<INF: elapsed=traffic.player_finish
	traffic.end_race()
	if not Audio.voice_enabled and not demo: ui.banter.muted.crossed(traffic.rank)
	if traffic.rank==1: arcade.score += 5000
	night.finish()
	story.finish(self)
	_clear_controls()
	Audio.stop(&"boost")
	Audio.stop(&"warning_laser")
	Audio.play_once(&"finish_burst")
	camera.start_finish()
	Engine.time_scale = .42
	ui.open(&"cross")
	if story.link: print("FLIGHT STATS fast=",flight.fast_lanes," landings=",flight.landings," air cells=",flight.collected)
	print("EXPRESS COMPLETE " if story.link else "COMPLETE ",[story.chapter,elapsed,arcade.score,traffic.rank] if story.link else story.pending," total ",story.total," hits ",arcade.hits," gates ",arcade.gates," passed ",traffic.passed," encounters ",traffic.queued)

func _cross(dt: float) -> void:
	var step := dt/Engine.time_scale
	var old := story.cross_time
	story.cross_time += step
	# Stop on the side-on finish shot, before the transition covers it.
	# Continuing resumes this same timeline without paying out a second time.
	var show_board := old<Book.RESULTS_AT and story.cross_time>=Book.RESULTS_AT
	if show_board: story.cross_time=Book.RESULTS_AT
	if story.cross_time>=.55 and old<.55:
		Engine.time_scale = 1.
		Audio.play_once(&"chapter_clear")
	if story.cross_time>=.56 and old<Book.RESULTS_AT and (Audio.radio_left<=0. or story.cross_time>=1.1):
		tower.finish_line()
	var t := clampf(story.cross_time/Book.CROSS_SECONDS,0.,1.)
	# Coast under the camera without accelerating back to race pace at the cut.
	var entry := clampf(story.entry_speed*.42,28.,84.)
	distance = story.entry_station+Book.CROSS_SECONDS*t*lerpf(entry,38.,.5*t)
	speed = lerpf(entry,38.,t)/Engine.time_scale
	pilot.lateral = story.entry_x*(1.-smoothstep(.0,.93,t))
	pilot.velocity = 0.
	road.advance(distance,world_time,pilot.lateral,pilot.power)
	traffic.finish_shot(distance,story.cross_time)
	var pose: Transform3D = road.course.frame(distance,pilot.lateral)
	pilot.transform = Transform3D(pose.basis,pose.origin-road.center.origin)
	pilot.animate(world_time,dt,_ratio(),.35,0.,.55*(1.-t))
	camera.finish_shot(pilot.transform,t,story.entry_x,story.link)
	Audio.dynamics(speed,0.,dt)
	if show_board:
		tower.open_board()
		_enter(Phase.STANDINGS)
		_stop_loops()
		Audio.bed_goal=.68
		ui.open(&"standings")
		return
	if t<1.: return
	_next_grid()
	ui.open(&"grid")
	_grid_shot(-Book.GRID_SECONDS)
	_stage_music(Book.GRID_SECONDS+Book.COUNT_SECONDS)
	tower.grid_reply(departure_reply)
	departure_reply=""

func _next_grid() -> void:
	Engine.time_scale = 1.
	_clear_controls()
	story.enter(story.chapter+1 if story.link else story.chapter,not story.link)
	_enter(Phase.GRID)
	reset_run(true)
	tower.begin(self)

func continue_stage() -> void:
	if phase!=Phase.STANDINGS: return
	if ui.gallery.playing:
		ui.gallery.return_to_book(ui)
		return
	departure_reply=tower.departure()
	if packs:
		if not await ensure_race(story.chapter*2+int(story.link)+1,_next_grid): return
		_launch_grid()
		tower.grid_reply(departure_reply)
		departure_reply=""
		return
	if String(Audio.radio_key).begins_with("riff_board_"): Audio.silence()
	_enter(Phase.CROSS)
	ui.open(&"depart")

func _grid_shot(seconds:float) -> void:
	# Compose over the exact camera the first driving tick will use, including
	# the solo flypast. Only the camera and idle effects move before GO.
	if boss(): eclipse.camera_pose()
	else: camera.follow(road.course,distance,0.,0.,0.,0.)
	camera.grid_shot(road.center.basis,seconds,story.link)

func _story_line() -> float:
	if boss():
		demo_boost = eclipse.armed
		return eclipse.steer()
	if road.course.finale(distance)>=0.:
		demo_boost=night.auto_boost()
		return night.steer()
	var e := traffic.nearest(distance)
	var line: float = road.course.curvature(distance+41.)/Track.MAX_CURVATURE*1.82
	var local_s := distance-story.offset
	if local_s<184. or local_s>Book.FINISH-395.: line = 0.
	for item in traffic.items:
		if item.active and item.kind==&"repair" and item.s>=distance and item.s-distance<113.: line = 0.
	if e:
		var gap := e.anchor-distance
		if e.serial!=planned:
			planned = e.serial
			beam_line = 0.
		if gap<maxf(162.,speed*1.72):
			line = e.line
			if e.kind==&"laser" and not e.portal:
				var predicted := e.direction*Director.laser_x(maxf(0.,e.sweep_time)+maxf(gap,0.)/maxf(speed,23.),e.sweep_rate)
				if story.chapter==2 and not story.link:
					predicted = e.direction*Director.laser_x(traffic.beat+gap/maxf(speed,23.)/.445,4.6)
				if beam_line==0. or (absf(predicted-beam_line)<3. and gap>speed*.75):
					beam_line = -5. if predicted>=0. else 5.
				line = beam_line
		if e.kind==&"laser" or arcade.energy<=.01 or arcade.gate_time>0.: demo_boost = false
		elif arcade.energy>=89. and local_s>1010. and story.chapter!=0: demo_boost = true
	else: demo_boost = false
	# After ignoring both earlier instructions the demonstration driver
	# finally follows Lan's spoken direction. Use the ordinary steering.
	if story.link:
		if flight.express:
			line=flight.lane
			demo_boost=false
		elif e and e.express_ramp and e.anchor-distance<300.:
			line=e.x
			demo_boost=e.anchor-distance<171. and arcade.energy>0.
	if not story.link and story.chapter==3 and tower.bluff!=tower.NONE and distance>=38050. and distance<39750.:
		line=tower.bluff*Track.WING*Track.window(distance,38060.,38500.,39500.,39740.)
	if not story.link and story.chapter==0 and distance>Track.Dusk.LIP-36. and distance<Track.Dusk.BANK+125.:
		line=-5.4*Track.window(distance,Track.Dusk.LIP-36.,Track.Dusk.LIP+95.,Track.Dusk.BANK-43.,Track.Dusk.BANK+125.)
	if road.course.city==1:
		for hole:float in road.GAPS:
			if distance>hole-390. and distance<hole+45.: line=Track.ramp_lane(hole)
	target = line
	return clampf((line-pilot.lateral)*.48-pilot.velocity*.023,-1.,1.)

func _autopilot() -> float:
	if story.active: return _story_line()
	var e := traffic.nearest(distance)
	var approach: float = road.course.curvature(distance+42.)/Track.MAX_CURVATURE
	var line := approach*2.46*smoothstep(15.,117.,absf(Track.crest_distance(distance)))
	wait_for_beam = false
	if e:
		var gap := e.anchor-distance
		if planned!=e.serial:
			planned = e.serial
			beam_line = 0.
		if gap<maxf(160.,speed*1.5):
			line = e.line
			if e.kind==&"laser":
				# Brake on the first approach, then release into the opening.
				wait_for_beam = e.serial==4 and gap>83.
				if wait_for_beam:
					line = 0.
				else:
					var arrival := maxf(0.,gap)/maxf(16.,speed)
					var forecast := Director.laser_x(e.sweep_time+arrival)
					if beam_line==0.:
						beam_line = -4.2 if forecast>=0. else 4.2
					if absf(forecast-beam_line)<2.7 and gap>speed*.56:
						beam_line = -signf(forecast)*4.2
					line = beam_line
		if e.serial==0 and distance<117.:
			line = 0.
		if (distance>523. and distance<719.) or (distance>1670. and distance<1760.):
			line = 0.
		# Keep the horizon centered until the downhill is visible. No encounter
		# is scheduled in the first 170 m after either crest.
		var apex := Track.crest_distance(distance)
		if apex>=-74. and apex<=5. and gap>155.:
			line = 0.
		if e.kind==&"laser" or arcade.energy<=.01 or arcade.gate_time>0.:
			demo_boost = false
		elif distance>=1790. and arcade.energy>=60.:
			demo_boost = true
	target = line
	return clampf((target-pilot.lateral)*.48-pilot.velocity*.023,-1.,1.)

var credit_visible := true
var fps_window: JavaScriptObject

func _layout_web() -> void:
	var win := get_window()
	var wide := win.size.x*9 > win.size.y*16
	var mode := Window.CONTENT_SCALE_ASPECT_EXPAND if wide else Window.CONTENT_SCALE_ASPECT_KEEP
	if win.content_scale_aspect != mode: win.content_scale_aspect = mode
	var width := maxf(1920.,1080.*win.size.x/maxi(1,win.size.y))
	var margin := (width-1920.)*.5
	ui.offset_left=margin
	ui.offset_right=-margin
	ui.veil.offset_left=-margin
	ui.veil.offset_right=margin
	ui.queue_redraw()
	var safe = JavaScriptBridge.get_interface("window").neonInsets()
	var left := maxf(0.,float(safe.left)*width-42.)
	var right := maxf(0.,float(safe.right)*width-42.)
	var top := maxf(0.,float(safe.top)*1080.-20.)
	var bottom := maxf(0.,float(safe.bottom)*1080.-39.)
	hud.safe=Vector4(left,top,right,bottom)
	controls.safe=hud.safe
	hud.queue_redraw()
	controls.queue_redraw()

func _on_drawn() -> void:
	if profile.settings.show_fps: fps_window.neonDrawn()


func _process(_delta: float) -> void:
	if web_display:
		var show_credit:bool = not loading_stage and not ui.gallery.opened and ui.page in [&"intro",&"menu"]
		if show_credit!=credit_visible:
			credit_visible = show_credit
			JavaScriptBridge.eval("document.getElementById('credits')?.toggleAttribute('hidden',%s)" % str(not show_credit))
		var covered: bool = ui.page in [&"settings",&"help",&"chapters"] or ui.gallery.opened
		var hide_world: bool = covered and not loading_stage and not web_display.testing
		if get_window().disable_3d != hide_world: get_window().disable_3d = hide_world
		web_display.tick(not loading_stage and phase in [Phase.ATTRACT,Phase.RUNNING] and not ui.gallery.opened)
		web_display.watch(phase==Phase.RUNNING and not loading_stage and not covered)

func _physics_process(dt: float) -> void:
	if loading_stage: return
	ui.step(dt)
	if observer: observer.step(self)
	if ui.gallery.opened:return
	if encore.active: encore.step(self,dt)
	if phase==Phase.INTRO: return
	if phase==Phase.STANDINGS:
		# Only the unattended story replay advances on a timer.
		if story.auto and ui.age>=4.5: continue_stage()
		elif not story.auto: tower.standings_idle(dt)
		return
	if phase not in [Phase.PAUSED,Phase.RESULTS,Phase.GRID,Phase.COUNTDOWN]: world_time += dt
	match phase:
		Phase.CROSS: _cross(dt)
		Phase.GRID:
			var remaining:float = maxf(0.,Book.GRID_SECONDS-ui.age)
			_grid_shot(-remaining)
			pilot.animate(world_time-Book.COUNT_SECONDS-remaining,dt,0.,0.)
			Audio.dynamics(0.,0.,dt)
			if remaining<=.00001: _countdown()
		Phase.ENDING: _ending(dt)
		Phase.ATTRACT,Phase.RUNNING:
			var start := Time.get_ticks_usec() if check_id=="profile" else 0
			if phase==Phase.RUNNING and not demo and not observer: rewind.capture(self,dt)
			if morning: _cruise(dt,true)
			else: _drive(dt)
			if start: drive_usec += Time.get_ticks_usec()-start
		Phase.COUNTDOWN:
			count_ticks -= 1
			if count_ticks==130: tower.start_prompt()
			_idle_controls(dt,true)
			var age := Book.COUNT_SECONDS-count_ticks/60.
			if story.active:
				_grid_shot(age)
				Audio.dynamics(0.,0.,dt)
			pilot.animate(world_time-count_ticks/60. if story.active else age,dt,0.,0.)
			if count_ticks<=0: _launch()
			elif count_ticks%60==0: Audio.play_once(&"countdown")
		Phase.CRASH:
			impact_age += dt/Engine.time_scale
			wreck_time += dt
			if impact_age>=.86: Engine.time_scale = 1.
			if missed_jump:
				_fall(dt)
			else:
				pilot.tumble(wreck_time)
				camera.follow(road.course,distance,pilot.lateral,0.,_ratio(),dt,wreck_time)
			if wreck_time>=.91:
				_results()
				return
		Phase.PAUSED,Phase.RESULTS:
			if phase==Phase.RESULTS and story.active and ui.page==&"summary":
				tower.summary_line()
				if story.auto and ui.age>6.: home()
			return
	_update_display()

func _fall(dt:float) -> void:
	distance+=speed*dt/road.course.metric(distance,pilot.lateral)
	var drop:=15.*wreck_time*wreck_time
	road.advance(distance,world_time,pilot.lateral,0.,-drop)
	pilot.transform=road.course.frame(distance,pilot.lateral)
	pilot.position-=road.center.origin+Vector3.UP*(drop-pilot.air)
	pilot.rotate_object_local(Vector3.RIGHT,-.95*wreck_time)
	camera.height=-drop*.55
	camera.follow(road.course,distance,pilot.lateral,0.,_ratio(),dt)

func _lift_at(s:float) -> float:
	var kicker:=events.works.lift(s,pilot.lateral)
	if kicker>0.: return kicker
	if boss() and eclipse.raid>=0.:
		return 3.75*(1.-smoothstep(.0,.57,absf(eclipse.raid-2.88)))
	return flight.lift(s)

func _pedals() -> void:
	braking = not demo and Input.is_action_pressed("brake")
	if braking:
		start_boost=0.
		start_grace=0
	throttle = demo or start_boost>0. or (Input.is_action_pressed("gas") and not braking)

func _engine(dt:float) -> void:
	arcade.tick(dt,demo and demo_boost,distance,pilot.lateral,throttle,start_boost>0.)
	start_boost=maxf(0.,start_boost-dt)
	if not throttle:
		# Once launched, carry momentum until the landing deck.
		if road.course.open_gap(distance): return
		if road.course.city==1 and distance<flight.bridge-Track.HALF_GAP+flight.reach: return
		# The brake wins over gas, a stored boost, slipstream and FLOW.
		var resistance:=104.+.2*speed if braking else 16.+speed*.085
		speed=move_toward(speed,0.,dt*resistance)
		return
	var manual:=arcade.mode==&"manual"
	var target_speed:=BASE_SPEED
	if road.course.city==0: target_speed+=Track.Dusk.downhill(distance)
	var acceleration:=lerpf(94.,61.,smoothstep(30.,116.,speed))
	if arcade.strip_time>0.:
		# Keep any faster entry or FLOW speed when the extra thrust expires.
		var full_power:=manual or arcade.flow_left>0.
		target_speed=maxf(speed,Arcade.STRIP_BOOST_SPEED if full_power else Arcade.STRIP_SPEED)
		acceleration=285. if full_power else 235.
	elif arcade.flow_left>0.:
		target_speed=Arcade.FLOW_SPEED
		acceleration=186.
	elif manual:
		target_speed=Arcade.MAX_SPEED
		acceleration=110.
		if speed>=Arcade.MAX_SPEED:
			target_speed=minf(speed+10.,Arcade.STRIP_BOOST_SPEED)
			acceleration=18./(1.+(speed-Arcade.MAX_SPEED)*.12)
	elif arcade.mode==&"gate":
		target_speed=Arcade.GATE_SPEED
		acceleration=110.
	elif traffic.drafting and speed>30.:
		target_speed=DRAFT_SPEED
		acceleration=118.
	if pilot.launch_time>0.:
		target_speed=maxf(target_speed,BASE_SPEED+[0.,15.,27.,42.][pilot.launch_tier])
	if speed>target_speed: acceleration=43.
	speed=move_toward(speed,target_speed,acceleration*dt)

func _terrain(old:float) -> void:
	var last:float=road.course.finale(distance)
	if last>=0.:
		var jump:=Track.Night.arc(road.course.stage(),last)
		if jump.y>0. and last>=jump.x+jump.y-12. and pilot.air>0.: pilot.cleared_jump=true
		return
	if not story.active or story.link: return
	if story.chapter==0:
		if old<Track.Dusk.BANK-10. and distance>=Track.Dusk.BANK-10. and pilot.air>0.:
			pilot.cleared_jump=true
	elif story.chapter==1:
		var u:float = distance-road.HIGH
		if old<road.HIGH and u>=0.: pilot.upper = absf(pilot.lateral-4.2)<3.
		if pilot.upper:
			if absf(pilot.lateral-4.2)>3.12 or u>=road.SKY_LENGTH:
				pilot.upper = false
				if u<road.SKY_LENGTH: pilot.air += pilot.deck
				pilot.deck = 0.
			else:
				pilot.deck = road.elevation(u)
				road.upper_contacts(old-road.HIGH,u,pilot,arcade)
				if floori(u/75.)>floori((old-road.HIGH)/75.):
					arcade.reward(&"upper",distance,pilot.lateral)
		for gap in road.GAPS:
			if old<gap+17. and distance>=gap+17. and pilot.air>.08:pilot.cleared_jump=true
	elif story.chapter==3:
		if road.course.overhead(distance) and absf(pilot.lateral)>Track.HALF: return
		events.surface(distance,pilot,arcade)

func _hits_rail(turn:float) -> bool:
	# The track limit also constrains the aerial path. It is not a wall in the air.
	var branch:bool=road.course.overhead(distance)
	var line:float=pilot.lateral-(road.course.branch(distance,pilot.lateral)*Track.WING if branch else 0.)
	var limit:float=Track.LIMIT if branch else road.course.half_width(distance)-Track.HULL_MARGIN
	return pilot.air<=0. and pilot.rise==0. and pilot.deck<=0. and pilot.rail_lock<=0. \
		and pilot.rail_contact==0. and arcade.immunity<=0. and absf(pilot.drift_grip)<.025 and speed>76. \
		and absf(line)>=limit-.001 and line*turn< -2.7 and line*pilot.velocity>=0.

func _idle_controls(dt:float,waiting:bool) -> void:
	if demo: return
	var axis:=Input.get_axis("left_bank","right_bank") if waiting else 0.
	if Input.is_action_pressed("left_bank") and Input.is_action_pressed("right_bank"):
		pilot.bank_tap=0.
	if not waiting:
		pilot.bank_tap=0.
		pilot.rev_tap=0.
	pilot.idle_controls(axis,waiting and Input.is_action_pressed("thrust"),dt)
	Audio.idle_load=minf(1.,absf(pilot.idle_bank)*.26+pilot.idle_rev)
	Audio.idle_burn=pilot.idle_rev

func _score_step(dt:float) -> void:
	var deck:=Audio.decks[Audio.current]
	if not deck.playing or deck.stream!=Audio.sounds.get(score.song): return
	var at:=deck.get_playback_position()
	var cue:=score.plan(at,dt/Engine.time_scale,distance-story.offset,speed,throttle and not braking,eclipse,Audio.fade_time>=Audio.fade_length)
	if cue.y>0.:
		Audio.rephrase(cue)
		if not check_id.is_empty(): print("REPHRASE ",score.song," ",at," -> ",cue.x," span=",cue.y," s=",distance-story.offset)

func _drive(dt: float) -> void:
	if events.works.slow>0.:
		events.works.slow=maxf(0.,events.works.slow-dt)
		dt*=1.-.52*smoothstep(.0,.13,events.works.slow)
	if arcade.stop>0.:
		# Consume exactly 40 ms across fixed steps, including the fractional tick.
		var frozen := minf(dt,arcade.stop)
		arcade.stop -= frozen
		dt -= frozen
		if dt<=0.: return
	var fifth:=boss()
	start_grace=maxi(0,start_grace-1)
	_pedals()
	if story.active and phase==Phase.RUNNING: _score_step(dt)
	if phase==Phase.RUNNING and tower.temper.active and tower.temper.drive(self,dt): return
	_idle_controls(dt,phase==Phase.RUNNING and not throttle and speed<.5)
	if not demo and not departed and not throttle and world_time>1.25 and (fifth or story.preview>0.):
		tower.start_prompt()
	if fifth and not departed and not throttle:
		# The solo boss intro waits for input. Races start at the signal.
		if not Audio.voice_enabled and not demo: ui.banter.muted.drive(self,0.,dt)
		tower.step(dt,distance)
		pilot.animate(world_time,dt,0.,0.)
		road.advance(distance,world_time,pilot.lateral,pilot.power)
		camera.follow(road.course,distance,0.,0.,0.,dt)
		eclipse.camera_pose()
		return
	departed=departed or throttle
	if story.active and not story.link and not fifth and not (story.preview>0. and story.chapter==story.first):
		# The viaduct introduction follows the live approach. Retries keep their opening line.
		var call_at:float = [.55,3.25,.55,2.6][story.chapter]
		if (story.chapter!=1 or tower.attempts>0) and elapsed<call_at and elapsed+dt>=call_at:
			if story.chapter==0 and tower.attempts==0: tower.check_in()
			else: radio([1,3,4,5][story.chapter])
	if fifth: eclipse.pilot_x = pilot.lateral
	var steer := _autopilot() if demo else Input.get_axis("left_bank","right_bank")
	if fifth and eclipse.age<eclipse.INTRO: steer = 0.
	var starting := start_boost>0.
	_engine(dt)
	elapsed += dt
	var turn:float = road.course.turn_at(distance,pilot.lateral)/Track.MAX_CURVATURE
	var manual := arcade.mode==&"manual"
	var hits_before := arcade.hits
	var old := distance
	var shift:bool=not demo and throttle and speed>42. and (queued_side!=0. or Input.is_action_just_pressed("shift_side"))
	var double_tap:=shift and queued_side!=0.
	if double_tap: steer = queued_side
	queued_side = 0.
	var on_fork:bool=road.course.overhead(distance)
	var origin_x:float=road.course.branch(distance,pilot.lateral)*Track.WING if on_fork else 0.
	var width_here:float=Track.HALF if on_fork else road.course.half_width(distance)
	var steer_scale:=smoothstep(0.,26.,speed)
	steer*=steer_scale
	var drifting:bool=demo or pilot.auto_drift(steer,turn,speed,braking)
	pilot.support_height=_lift_at(distance+speed*dt)
	pilot.maneuver(dt,steer,turn,speed,drifting,shift,false,arcade,distance,width_here-Track.HULL_MARGIN,origin_x,road.course)
	if shift and pilot.dash==.2: dash_double_tap=double_tap
	if pilot.release>0:
		arcade.build_flow(float([0,9,18,30][pilot.release]),distance,pilot.lateral)
		arcade.energy=minf(100.,arcade.energy+float([0,5,10,16][pilot.release]))
		if throttle:
			var impulse:float=[0.,15.,27.,42.][pilot.release]
			speed+=minf(impulse,maxf(0.,252.-speed))
		else: pilot.launch_time=0.
	pilot.update_sonic(manual or (throttle and arcade.flow_left>0.),speed)
	var step:float=speed*dt/road.course.metric(distance,pilot.lateral)
	var hands_free:=throttle and not demo and not shift and absf(steer)<.05
	var guide_velocity:=events.guide(distance,step,dt,hands_free)
	var fraction: float = pilot.drive(steer,step,dt,road.course,distance,arcade.intensity,guide_velocity,manual)
	distance += step*fraction
	var hole:float=road.course.bridge_at(distance)
	var launching:=hole!=INF and old<hole-Track.HALF_GAP
	if launching:
		var lane:=Track.ramp_lane(hole)
		if absf(pilot.lateral-lane)>Track.RAMP_HALF or pilot.air<Track.RAMP_HEIGHT-.2:
			missed_lane=lane
		elif speed>=BASE_SPEED:
			flight.bridge=hole
			flight.reach=lerpf(80.,190.,smoothstep(BASE_SPEED,222.,speed))
			pilot.spring_speed=-3.6
			Audio.play_once(&"slingshot",-4.)
	if missed_lane!=0. or (speed<BASE_SPEED and (launching or (road.course.open_gap(distance) and not road.course.open_gap(old)))):
		missed_jump=true
		if launching:
			tower.failure=hole
			tower.failure_kind=&"gap"
		_stop_loops()
		Audio.bed_goal=.06
		_enter(Phase.CRASH)
		ui.open(&"")
		crashed.emit(distance)
		return
	_terrain(old)
	if pilot.wave==pilot.WAVE_LIFE: pilot.anchor_slam(distance)
	if _hits_rail(turn):
		# Resolve the actual outward approach once, before calculating traffic.
		var side:=signf(pilot.lateral-origin_x)
		var load:=smoothstep(2.,20.,absf(pilot.velocity))
		var loss:=speed*lerpf(.065,.22,load)
		arcade.break_flow()
		pilot.rail_lock=.42
		pilot.rail_contact=side
		speed-=loss
		pilot.lateral-=side*.51
		pilot.strike(-side,lerpf(.24,.57,load))
		arcade.flash=1.
		arcade.event.emit(&"scrape",&"rail",distance,origin_x+side*width_here,loss*3.6)
		Audio.play_once(&"scrape")
	road.advance(distance,world_time if story.active else elapsed,pilot.lateral,pilot.power,pilot.deck+pilot.air)
	flight.step(old,dt)
	if fifth: eclipse.step(dt)
	else:
		if phase==Phase.RUNNING: events.step(old,distance,dt)
		traffic.advance(distance,pilot.lateral,speed,elapsed,dt,fraction<1. or (manual and pilot.sweep.is_colliding()))
	# Terrain and truck ramps are resolved after the longitudinal sweep.
	# Draw the hull at the height used by contact checks in this very tick.
	pilot.position=road.course.frame(distance,pilot.lateral).origin-road.center.origin+pilot.basis.y*(pilot.deck+pilot.air)
	camera.wind = move_toward(camera.wind,1. if traffic.drafting and speed>30. else 0.,dt*9.)
	camera.update_speed(speed,dt,manual,throttle and arcade.flow_left>0.,throttle and arcade.strip_time>0.,manual and not starting)
	road.asphalt.set_shader_parameter("laser",traffic.projection)
	road.asphalt.set_shader_parameter("rhythm",1.-fposmod(traffic.beat,1.) if traffic.act==2 else 0.)
	road.asphalt.set_shader_parameter("preview",clampf(speed*.79,90.,205.))
	var slam:=Vector4.ZERO
	if pilot.wave>0.:
		slam=Vector4(pilot.wave_center.x,pilot.wave_center.y-distance,pilot.wave/pilot.WAVE_LIFE,pilot.WAVE_RADIUS)
	road.asphalt.set_shader_parameter("slam",Vector4.ZERO if pilot.wave_upper else slam)
	if road.flyover.visible:
		road.deck_finish.set_shader_parameter("slam",slam if pilot.wave_upper else Vector4.ZERO)
	road.asphalt.set_shader_parameter("breach",eclipse.breach)
	if phase==Phase.RUNNING and story.active: night.step(old,dt)
	Audio.tunnel(maxf(night.muffle,maxf(road.course.light(distance),events.works.fade*.88)))
	arcade.score_step(distance-story.start_station() if story.active else distance,speed,dt)
	if arcade.rub_loss>0.:
		if arcade.hits==hits_before:
			var loss:=speed*arcade.rub_loss
			speed-=loss
			pilot.shove=arcade.rub_side*.22
			pilot.kick=.22
			pilot.contact_side=-arcade.rub_side
			pilot.contact_age=.17
			pilot.velocity=lerpf(pilot.velocity,arcade.rub_side*3.,.38)
			arcade.event.emit(&"scrape",&"body",distance,pilot.lateral-arcade.rub_side*1.7,loss*3.6)
			Audio.play_once(&"scrape",-3.)
		arcade.rub_loss=0.
	if arcade.hits!=hits_before:
		var vehicle := arcade.damage_source in [&"racer",&"hauler",&"patrol"]
		var width := 2.97 if arcade.damage_source==&"hauler" else (2.56 if arcade.damage_source==&"patrol" else 2.26)
		var glance := smoothstep(.36,.9,arcade.damage_offset/width) if vehicle else 0.
		var severity := lerpf(1.,.39,glance)
		var loss := .41 if arcade.damage_source==&"hauler" else (.32 if vehicle else .44)
		speed *= 1.-loss*severity
		pilot.strike(arcade.damage_side,severity)
	var burst := maxf(arcade.intensity,.65*(1.-smoothstep(0.,.72,elapsed)) if throttle and not demo else 0.)
	burst=maxf(burst,pilot.launch_burst())
	pilot.animate(world_time if story.active else elapsed,dt,_ratio(),1. if throttle else 0.,turn,burst,arcade.immunity)
	if phase==Phase.RUNNING and not Audio.voice_enabled and not demo:
		ui.banter.muted.drive(self,distance-old,dt)
	if phase==Phase.RUNNING and not arcade.destroyed and (story.active or not demo):
		tower.step(dt,old)
	# Keep the landing in view, then ride above the elevated surface.
	var camera_lift:float=pilot.air*lerpf(.58,1.,flight.camera_follow)
	if road.course.open_gap(distance): camera_lift=pilot.air
	camera.height = pilot.deck+camera_lift+(pilot.compression*.62-pilot.kick*.14)*camera.shake_strength
	camera.drift = pilot.drift_turn
	camera.launch=pilot.launch_envelope()
	camera.flow_speed=smoothstep(218.,264.,speed) if throttle and arcade.flow_left>0. else 0.
	camera.punch = (pilot.kick*.54+smoothstep(.12,.36,pilot.sonic_wave)*.56)*camera.shake_strength
	camera.follow(road.course,distance,pilot.lateral,pilot.velocity,_ratio(),dt,-1.,burst,arcade.immunity)
	if phase==Phase.RUNNING and tower.temper.recover>0.: tower.temper.settle(self,dt)
	if phase==Phase.RUNNING:
		Audio.dynamics(speed,arcade.intensity,dt,camera.wind,camera.launch,camera.flow_speed,pilot.drift_charge())
	arcade.publish()
	if fifth and not arcade.destroyed:
		eclipse.camera_pose()
		if eclipse.death>=0.:
			night.finish()
			_enter(Phase.ENDING)
			ui.open(&"ending")
			_clear_controls()
			print("VICTORY time=",elapsed," score=",arcade.score," gates=",eclipse.shots," missed=",eclipse.missed," min_free=",eclipse.min_free," warning=",eclipse.warning_min)
		return
	if story.active and distance-story.offset>=Book.FINISH and not arcade.destroyed:
		_finish_chapter()
		return
	if arcade.destroyed:
		if demo and not story.active:
			reset_run()
			return
		_stop_loops()
		Audio.bed_goal = .06
		_enter(Phase.CRASH)
		ui.open(&"")
		Engine.time_scale = SLOW_MO
		if story.active: radio(13)
		pilot.impact(arcade.damage_side)
		crashed.emit(distance)

func _update_display() -> void:
	var active:=phase==Phase.RUNNING or phase==Phase.PAUSED
	var flow:=smoothstep(0.,.45,arcade.flow_left) if active and throttle else 0.
	pilot.coat.set_shader_parameter("flow",flow)
	pilot.jet.set_shader_parameter("flow",flow)
	pilot.jet.set_shader_parameter("sprint",camera.sprint if active else 0.)
	road.asphalt.set_shader_parameter("flow",flow)
	hud.lens.set_shader_parameter("flow",Vector2(flow,arcade.flow_edge/.58 if active else 0.))
	sky.advance(distance,world_time if story.active else elapsed,camera.reference_fov,road.course,road.center)
	if story.active: vistas.advance(distance,speed,world_time,hud,sky,road)
	var city:int=story.chapter if story.active else 0
	halo.listen(city)
	lighting.illuminate(distance,world_time)
	if check_id=="line_film": $Instruments.visible=false
	eclipse.art.environment(road.course.scenery(distance),world_time,morning)
	night.advance()
	spectacle.present(active and story.active and not story.link and not morning and road.course.finale(distance)<-680. and eclipse.salvage<0.)
	if story.active and phase in [Phase.RUNNING,Phase.CROSS,Phase.GRID,Phase.COUNTDOWN]: Audio.weather = Book.storm(road.course.scenery(distance))
	var current := floori(distance/Track.SECTOR)
	if not story.active and not morning and current != sector:
		sector = current
		sector_changed.emit(sector)
		arcade.event.emit(&"sector",&"route",distance,pilot.lateral,sector)
		hud.show_sector(sector,elapsed)
	var flash := maxf(0.,.83-impact_age*3.1) if phase == Phase.CRASH and not missed_jump else 0.
	if hud.visible: hud.refresh(speed,distance,elapsed,flash)

func _ending(dt:float) -> void:
	eclipse.credits(dt)
	if eclipse.death>=eclipse.END:
		_summary()
		return
	_cruise(dt,false)

func _cruise(dt:float,menu:bool) -> void:
	var t:float = eclipse.DAWN+world_time if menu else eclipse.death
	var steer:=clampf(-pilot.lateral*.54-pilot.velocity*.042,-1.,1.)
	var accel:=0.
	var desired:=92.
	if t>=eclipse.DAWN:
		desired=38.
		steer=sin(t*.42)*.061
	elif t>=eclipse.FILM:
		accel=smoothstep(eclipse.FILM,eclipse.FILM+4.4,t)
		desired=lerpf(98.,218.,accel)
		# Six o'clock: the city holds the stick for two seconds, then she hands it back.
		# Keep his hand gentle and near the centre so the dolly keeps its side.
		if not menu and not demo and (t<eclipse.SIX or t>=eclipse.SIX+2.):
			steer=clampf(Input.get_axis("left_bank","right_bank")*.45-pilot.lateral*.32-pilot.velocity*.04,-1.,1.)
	elif eclipse.free_flight():
		steer=eclipse.steer() if demo else Input.get_axis("left_bank","right_bank")
		desired=BASE_SPEED
		if not demo:
			_pedals()
			_engine(dt)
			desired=speed
			accel=arcade.intensity
	elif not menu: desired=67.
	if t>=eclipse.FILM and arcade.mode!=&"": arcade._set_mode(&"",distance,pilot.lateral)
	speed = move_toward(speed,desired,(340. if t>=eclipse.DAWN else 63.)*dt)
	pilot.drive(steer,speed*dt,dt,road.course,distance)
	if not menu and t>=eclipse.FILM and t<eclipse.DAWN: pilot.lateral=clampf(pilot.lateral,-2.2,2.2)
	distance+=speed*dt
	road.advance(distance,world_time,pilot.lateral,pilot.power)
	pilot.animate(world_time,dt,_ratio(),accel,0.,accel)
	if not menu:
		eclipse.camera_pose()
		Audio.dynamics(speed,accel,dt)
	else:
		camera.follow(road.course,distance,pilot.lateral,0.,.19,dt)

func _summary() -> void:
	Engine.time_scale=1.
	story.finish(self)
	var previous_time:float=profile.story_fastest
	var previous_best:int=profile.story_best
	if not story.auto and story.first==0 and not story.preview_link and story.preview==0.: profile.finish_story(story.total,story.seconds)
	_stop_loops()
	Audio.clear_scene()
	_enter(Phase.RESULTS)
	ui.open(&"summary")
	Audio.play_once(&"results_down")
	Audio.music(&"menu",2.)
	tower.prepare_summary(previous_time,previous_best)
	print("STORY END ",story.total," seconds ",story.seconds)
