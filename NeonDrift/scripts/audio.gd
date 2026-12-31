extends Node
## Each effect uses a mastered sample. Only speed and chain vary pitch in play.
signal cue(name: StringName)
const TOWER := preload("res://scripts/tower_lines.gd").TEXT
const BUSES := [&"Master",&"Music",&"SFX"]
var showcase := OS.get_cmdline_user_args().has("--check=line_film") or OS.get_cmdline_user_args().has("--check=line_show")
const MUSIC := [&"menu",&"drive",&"midnight",&"violet",&"rain",&"boss",&"ending",&"coast",
	&"cloudline",&"mirror_error",&"before_sun"]
const COMBAT := [&"overflight",&"beam_charge",&"beam_cast",&"resonate",&"lance_hit",&"shear",&"lock",&"detonate",&"rupture",&"breaker"]
const RADIO := [&"radio_01",&"radio_02",&"radio_03",&"radio_04",&"radio_05",&"radio_06",&"radio_07",&"radio_08",&"radio_09",&"radio_10",&"radio_11",&"radio_12",&"radio_13"]
const LOOP := [&"engine",&"wind",&"boost",&"warning_laser",&"downpour",&"drift_charge"]
const NIGHT := [&"bloom",&"whale",&"coil",&"magnet",&"glass",&"mirror",&"surge",&"relay",&"nightfall",&"catapult",&"dive",&"crest",&"reflect",&"salvo"]
const ACTION := COMBAT+NIGHT
const EFFECTS := ACTION+LOOP+[
	&"finish_burst",&"chapter_clear",&"thunder",&"results_down",&"countdown",&"go",
	&"ui_move",&"ui_select",&"ui_back",&"pause",&"resume",
	&"reward_cell",&"reward_near",&"reward_gate",&"reward_repair",&"reward_surplus",&"combo",
	&"damage",&"crash",&"sweep",&"warning_patrol",&"turn",&"approach",&"depleted",&"boost_start",
	&"edge_left",&"edge_right",&"landing",&"wash",&"sonic_boom",&"slingshot",&"scrape",&"strike_synth",
	&"knock_low",&"knock_high",&"knock_good",&"knock_bad"]
const FILES := EFFECTS+RADIO+MUSIC
var weather := 0.
var rainfall := 0.
# Trim is relative to the user-controlled bus faders.
const TRIM := {&"thunder":-8.,&"finish_burst":-5.,&"chapter_clear":-5.,&"ui_move":-12.,&"ui_select":-3.,&"ui_back":-7.,&"pause":-5.,&"resume":-5.,
	&"countdown":-4.,&"go":-2.,&"reward_cell":-5.,&"reward_near":-4.,&"reward_gate":-5.,
	&"reward_repair":-3.,&"reward_surplus":-7.,&"combo":-6.,&"damage":-1.,&"crash":0.,
	&"results_down":-1.,&"sweep":-9.,&"warning_patrol":-9.,&"turn":-13.,&"approach":-8.,
	&"depleted":-8.,&"boost_start":-5.,&"knock_low":-2.,&"knock_high":-2.,&"wash":-2.}
var sounds := {}
var deferred_lines: Array[StringName] = []
var files := {}
var shots: Array[AudioStreamPlayer] = []
var loops: Array[AudioStreamPlayer] = []
var decks: Array[AudioStreamPlayer] = []
var drop:=0.
var veil:=0.

var low := AudioEffectLowPassFilter.new()
var current := 0
var cursor := 0
var misses := 0
var plays := 0
var auditing := false
var heard := {}
var deck_gain := Vector2.ZERO
var mix_start := Vector2.ZERO
var rephrasing:=false
var pulse_offset:=0.
var outgoing_pulse_offset:=0.
var fading_tail:AudioStreamPlayer
var tail_volume:=0.
var tail_left:=0.
var fade_time := 0.
var fade_length := 0.
var bed := .53
var bed_goal := 1.
var fast := 0.
var slip_air:=0.
var launch_air:=0.
var flow_bass:=0.
var rush := 0.
var idle_load:=0.
var idle_burn:=0.
var boost_goal := 0.
var boost_amp := 0.
var drift_goal := 0.
var drift_amp := 0.
var road_volume := 0.
var road_on := false
var frozen := false
var tier := 1.
var collected := 0
# Keep the former level at the default 85% effects setting, independently of engines.
const VOICE_DB := -2.61
var voice_enabled := true
var menu_voice: AudioStreamPlayer
var menu_key: StringName = &""
var menu_left := 0.
var radio: AudioStreamPlayer
var seat:=AudioEffectPanner.new()

# The recording pipeline assigns driver voices by prefix. Use the same
# rule for the public-channel badge and the cabin pan on every take.
# Index the actual starting grid. White Night has no chapter of her own.
const DRIVER_GRID:={"ling":0,"zi":1,"chi":2,"yan":3,"bai":4}
var public_calls:={}
# Same left/right ratio as the recorded passenger-side sunrise.
const PASSENGER_PAN := .48

func seat_pan(value:float,remote:=false) -> void:
	seat.pan=clampf(value,-1.,1.)
	var bus:=&"Cabin" if value!=0. else (&"Comms" if remote else &"Master")
	if radio and radio.bus!=bus: radio.bus=bus

var radio_id := 0
var radio_key: StringName = &""
# Keep only the part of a take that matches the current road layout.
# The original recordings remain intact for the radio editor.
const RADIO_CUTS := {
	&"miles_lens_bridge":[.967,3.63,"小心。过了桥，就是拍照的地方。"],
	&"link_rain":[1.26,3.44,"前面连着两个跳台，别给他们机会！"],
	&"gap":[0.,1.05,"八百米，断桥！"], &"gap_600":[0.,1.05,"六百米，断桥！"],
	&"gap_400":[0.,1.14,"四百米，断桥！"], &"gap_200":[0.,1.065,"两百米，断桥！"],
	&"gap_short":[0.,.48,"断桥！"], &"wing":[0.,.54,"机翼！"],
	&"retry_gap":[0.,.94,"上回就在这儿。"],
}
const BRIEFING_TAIL:=2.65
var radio_text := ""
var radio_left := 0.
var radio_mix := 0.
var pickups_bus := -1
var wind_only := false

func transmit(n: int) -> void:
	speak(RADIO[n-1])

func call_length(id:StringName) -> float:
	var cut:Array=RADIO_CUTS.get(id,[])
	return sounds[id].get_length() if cut.is_empty() else cut[1]-cut[0]

func speak(id: StringName,passenger:=false) -> void:
	if showcase or not TOWER.has(id) or not sounds.has(id): return
	# Only pan live mono speech. The middle hiding place is itself a clue.
	var live:=passenger and not public_calls.has(id) and id not in [&"hide_zero",&"outtake"]
	var mono:bool=not sounds[id].stereo
	var remote:bool=mono and not live and id not in [&"hide_zero",&"outtake"]
	seat_pan(PASSENGER_PAN if live and mono else 0.,remote)
	var clip:Array=RADIO_CUTS.get(id,[])
	if voice_enabled:
		if not frozen and menu_left>0.: stop_menu_voice()
		_play(radio,id,VOICE_DB,1.,0. if clip.is_empty() else clip[0])
		radio_text = TOWER[id] if clip.is_empty() else clip[2]
	else:
		radio_text = ""
	radio_id = RADIO.find(id)+1
	radio_key = id
	# Muted cues still pace the story. They never publish a caption.
	radio_left = call_length(id)

func radio_active() -> bool:
	return voice_enabled and radio_left>0. and not radio_text.is_empty()

func menu_speak(id: StringName) -> void:
	stop_menu_voice()
	if not sounds.has(id) or not TOWER.has(id): return
	if not voice_enabled and id!=&"dial_yield": return
	menu_key = id
	menu_left = sounds[id].get_length()
	if id!=&"dial_master" and not AudioServer.is_bus_mute(0):
		_play(menu_voice,id,VOICE_DB,1.,0.)

func stop_menu_voice() -> void:
	menu_voice.stop()
	menu_key = &""
	menu_left = 0.

func _stop_radio() -> void:
	radio.stop()
	radio_text = ""

func silence() -> void:
	seat_pan(0.)
	_stop_radio()
	radio_left = 0.
	radio_id = 0
	radio_key = &""

func clear_scene() -> void:
	silence()
	drift_goal = 0.
	wind_only = false
	for p in shots:
		if p.get_meta("sound",&"") in ACTION: p.stop()

func begin_finale() -> void:
	# First Light Beyond reaches its 41.3 s downbeat as the sky clears 33 s after impact.
	music(&"ending",4.68,1.,8.25)
	for p in shots: p.stop()
	boost_goal = 0.
	wind_only = true
	play_loop(&"wind")

func _physics_process(dt:float) -> void:
	if menu_left>0.:
		menu_left -= dt/maxf(.01,Engine.time_scale)
		if menu_left<=0.: stop_menu_voice()
	if not frozen:
		radio_left = maxf(0.,radio_left-dt/maxf(.01,Engine.time_scale))
		if radio.playing and RADIO_CUTS.has(radio_key):
			if radio_left<=0. or radio.get_playback_position()>=RADIO_CUTS[radio_key][1]:
				radio.stop()
				radio_left=0.

func _voice(bus: StringName, label: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	# Web sample playback bypasses the project mixer and its bus effects.
	if OS.has_feature("web"): p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.name = label
	p.bus = bus
	add_child(p)
	return p

var tunnel_filter := AudioEffectLowPassFilter.new()
var chain := 0
const KICKS = preload("res://scripts/pulse_map.gd").KICKS
var capture_clock := not Engine.get_write_movie_path().is_empty()

func dominant_deck() -> AudioStreamPlayer:
	return decks[1-current] if rephrasing and deck_gain[1-current]>deck_gain[current] else decks[current]

func audible_time(player:AudioStreamPlayer=decks[current]) -> float:
	var t := player.get_playback_position()
	if not capture_clock:
		t += clampf(AudioServer.get_time_since_last_mix(),0.,.04)-AudioServer.get_output_latency()
	return maxf(0.,t)

func pulse(fallback: float) -> float:
	var deck := decks[current]
	var t := fallback
	if DisplayServer.get_name()!="headless" and deck.playing and deck.stream==sounds.get(&"violet"):
		var main:=dominant_deck()
		return _beat_at(audible_time(main))+(pulse_offset if main==deck else outgoing_pulse_offset)
	if sounds.has(&"violet"): t = fposmod(t,sounds[&"violet"].get_length())
	return _beat_at(t)

func _beat_at(t:float) -> float:
	var i := clampi(KICKS.bsearch(t),1,KICKS.size()-1)
	return i-1+inverse_lerp(KICKS[i-1],KICKS[i],t)

func tunnel(amount: float) -> void:
	tunnel_filter.cutoff_hz = lerpf(20000.,1550.,0. if showcase else amount)

func _ready() -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("window.neonStage?.('初始化音频')")
	for bus in [&"Music",&"SFX",&"Air",&"Pickups",&"Cabin",&"Comms"]:
		if AudioServer.get_bus_index(bus)<0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count-1
			AudioServer.set_bus_name(idx,bus)
			AudioServer.set_bus_send(idx,&"SFX" if bus in [&"Air",&"Pickups"] else &"Master")
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Cabin"),seat)
	# The takes already contain the short transmitter clicks. Narrow only
	# remote speech a little; leave the cabin, music and effects alone.
	var comms:=AudioServer.get_bus_index(&"Comms")
	var high_pass:=AudioEffectHighPassFilter.new()
	high_pass.cutoff_hz=195.
	var low_pass:=AudioEffectLowPassFilter.new()
	low_pass.cutoff_hz=5100.
	var presence:=AudioEffectEQ6.new()
	presence.set_band_gain_db(3,1.4)
	presence.set_band_gain_db(4,.7)
	AudioServer.add_bus_effect(comms,high_pass)
	AudioServer.add_bus_effect(comms,presence)
	AudioServer.add_bus_effect(comms,low_pass)
	pickups_bus = AudioServer.get_bus_index(&"Pickups")
	var hi := AudioEffectHighPassFilter.new()
	hi.cutoff_hz = 340.
	low.cutoff_hz = 1450.
	tunnel(0.)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Music"),tunnel_filter)
	var air := AudioServer.get_bus_index(&"Air")
	AudioServer.add_bus_effect(air,hi)
	AudioServer.add_bus_effect(air,low)
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -2.4
	limit.release = .12
	AudioServer.add_bus_effect(0,limit)
	var bank := FILES + [&"knock_breath"] # Lan’s breath is a cut from her dialogue.
	for id in TOWER:
		var prefix:=String(id).get_slice("_",0)
		if DRIVER_GRID.has(prefix): public_calls[id]=DRIVER_GRID[prefix]
		if id not in RADIO: bank.append(id)
	var split := OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.hasRacePacks"))
	for id in bank:
		var path := "res://assets/audio/%s.%s"%[id,"ogg" if id in MUSIC else "wav"]
		if TOWER.has(id): path = "res://assets/audio/tower/%s.wav"%id
		files[id] = path
		if split and id in MUSIC and id!=&"menu": continue
		if split and TOWER.has(id) and not FileAccess.file_exists(path+".import"):
			deferred_lines.append(id)
			continue
		var clip := _load_file(path)
		if clip==null:
			misses += 1
			continue
		sounds[id] = clip
		if clip is AudioStreamOggVorbis: clip.loop = true
	radio = _voice(&"Master","Tower")
	menu_voice = _voice(&"Master","MenuTower")
	for i in 16: shots.append(_voice(&"SFX","OneShot%02d"%i))
	for id in LOOP:
		loops.append(_voice(&"Air" if id==&"wind" else &"SFX","Loop_"+String(id)))
		if sounds.has(id): _prepare_loop(id)
	for i in 2: decks.append(_voice(&"Music","Deck%d"%i))
	print("AUDIO BANK assets=",bank.size()," effects=",EFFECTS.size()," missing=",misses," voices=",shots.size()+loops.size()+decks.size()+2)

func load_race_voices() -> bool:
	for id in deferred_lines:
		var clip := _load_file(files[id])
		if not clip: return false
		sounds[id] = clip
	print("RACE VOICES loaded=",deferred_lines.size())
	deferred_lines.clear()
	return true

func load_song(id: StringName) -> bool:
	if sounds.has(id): return true
	var clip := _load_file(files[id]) as AudioStreamOggVorbis
	if not clip: return false
	clip.loop = true
	sounds[id] = clip
	return true

func _load_file(path: String) -> AudioStream:
	if ResourceLoader.exists(path): return load(path)
	if not FileAccess.file_exists(path): return null
	if path.ends_with(".ogg"): return AudioStreamOggVorbis.load_from_file(path)
	return AudioStreamWAV.load_from_file(path)

func _prepare_loop(id: StringName) -> void:
	# The files already have seamless joins. Keep a non-looping copy for
	# one-shot warnings such as the pulse gate in the switchyard.
	var clip := (sounds[id] as AudioStreamWAV).duplicate() as AudioStreamWAV
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_begin = 0
	clip.loop_end = roundi(clip.get_length()*clip.mix_rate)
	sounds[String(id)+"_loop"] = clip

func apply_settings(settings: Dictionary) -> void:
	voice_enabled = settings.get("voice",true)
	if not voice_enabled:
		# Leave a paused call intact until the player's final choice on resume.
		if not frozen: _stop_radio()
		if menu_key!=&"dial_yield": stop_menu_voice()
	for bus in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		var level: float = settings[String(bus).to_lower()]*.01
		if showcase: level=.16 if bus==&"SFX" else 1.
		AudioServer.set_bus_volume_db(idx,linear_to_db(maxf(.0001,level)))
		AudioServer.set_bus_mute(idx,level<=0.)

func _play(p: AudioStreamPlayer, id: StringName, gain: float, pitch: float, offset: float, repeating:=false) -> void:
	var clip: AudioStream = sounds.get(String(id)+"_loop" if repeating else id)
	if not clip:
		misses += 1
		return
	p.stop()
	p.stream = clip
	p.set_meta("sound",id)
	p.pitch_scale = pitch
	p.volume_db = gain
	p.play(fposmod(offset,clip.get_length()) if offset>0. else 0.)
	plays += 1
	heard[id] = heard.get(id,0)+1
	if auditing:
		print("PLAY ",id," -> ",p.name," ",files[id]," length=",snappedf(clip.get_length(),.001)," pitch=",pitch," dB=",gain," active=",p.playing)
	cue.emit(id)

var attract := false
signal preview_contact

func play_once(id: StringName, gain:=0.) -> void:
	if attract and id in [&"damage",&"crash",&"scrape",&"strike_synth",&"detonate",&"edge_left",&"edge_right",&"landing"]:
		preview_contact.emit()
		return
	if id==&"knock_breath" and not voice_enabled: return
	var pitch := 1.
	if id==&"strike_synth":
		pitch = 1.+1.5*float(chain)/(chain+24.)
	if id in [&"reward_cell",&"reward_near"]:
		pitch = 1.+.024*mini(chain,22)
		collected += 1
	shots[cursor].bus = &"Pickups" if id in [&"reward_cell",&"reward_gate",&"reward_surplus",&"reward_repair",&"combo"] else &"SFX"
	_play(shots[cursor],id,TRIM.get(id,-6.)+gain,pitch,0.)
	cursor = (cursor+1)%shots.size()

func play_loop(id: StringName, gain:=0.) -> void:
	var i := LOOP.find(id)
	if i<0:
		misses += 1
		return
	if id==&"boost": boost_goal = 1.
	if loops[i].playing: return
	_play(loops[i],id,(-8. if i==3 else -72.)+gain,1.,0.,true)

func stop(id: StringName) -> void:
	if id==&"boost":
		boost_goal = 0.
		return
	for pool in [shots,loops,decks]:
		for p: AudioStreamPlayer in pool:
			if p.playing and p.get_meta("sound",&"")==id:
				_halt(p)

func _halt(p: AudioStreamPlayer) -> void:
	if auditing: print("STOP ",p.get_meta("sound",&"")," -> ",p.name)
	p.stop()

func drive_paused(value: bool) -> void:
	frozen = value
	if not value and not voice_enabled: _stop_radio()
	radio.stream_paused = value
	for p in shots:
		if p.get_meta("sound",&"") in ACTION: p.stream_paused = value
	for p in loops: p.stream_paused = value

func start_motors() -> void:
	road_on = true
	slip_air=0.
	flow_bass=0.
	launch_air=0.
	drive_paused(false)
	play_loop(&"engine")
	play_loop(&"wind")

func stop_motors() -> void:
	idle_load=0.
	idle_burn=0.
	drive_paused(false)
	road_on = false
	weather = 0.
	boost_goal = 0.
	drift_goal = 0.
	stop(&"warning_laser")
	tier = 1.
	collected = 0

func dynamics(speed: float, intensity: float, dt: float, slip:=0.,launch:=0.,flow:=0.,drift:=0.) -> void:
	slip_air=slip
	launch_air=launch
	flow_bass=flow
	drift_goal = lerpf(.15,1.,drift) if drift>0. and road_on and not wind_only else 0.
	var load:=.68*smoothstep(25.,117.,speed)+.12*smoothstep(117.,145.,speed)+.2*smoothstep(145.,217.,speed)
	fast = lerpf(fast,load,1.-exp(-dt*8.))
	rush = lerpf(rush,intensity,1.-exp(-dt*10.))
	low.cutoff_hz = 1350.+fast*2320.+rush*780.

# Same master on both decks. Leave tunnel EQ, ducking and radio gain alone.
func rephrase(cue:Vector2) -> void:
	var old:=decks[current]
	var song:StringName=old.get_meta("sound")
	outgoing_pulse_offset=pulse_offset
	if song==&"violet":
		pulse_offset+=4.*roundf((_beat_at(old.get_playback_position())-_beat_at(cue.x))/4.)
	mix_start=deck_gain
	current=1-current
	deck_gain[current]=0.
	mix_start[current]=0.
	_play(decks[current],song,-80.,1.,cue.x)
	fade_length=cue.y
	fade_time=0.
	rephrasing=true

func music(id: StringName, seconds:=1.2, level:=1., seek:=-1.) -> void:
	tunnel(0.)
	bed_goal = level
	var active := decks[current]
	if seek<0. and active.playing and active.get_meta("sound",&"")==id: return
	# Pause, restart or a results screen can interrupt a two-deck blend.
	# Release the outgoing voice instead of reusing it at full volume.
	if rephrasing:
		if deck_gain[1-current]>deck_gain[current]:
			current=1-current
			pulse_offset=outgoing_pulse_offset
		var spare:=1-current
		if not fading_tail: fading_tail=_voice(&"Music","ScoreTail")
		var temp:=fading_tail
		fading_tail=decks[spare]
		decks[spare]=temp
		tail_volume=fading_tail.volume_linear
		tail_left=.32
		deck_gain[spare]=0.
		rephrasing=false
	mix_start = deck_gain
	current = 1-current
	var next := decks[current]
	if seek>=0. or not next.playing or next.get_meta("sound",&"")!=id:
		_play(next,id,-70.,1.,maxf(0.,seek))
		mix_start[current] = 0.
	fade_length = maxf(seconds,.01)
	fade_time = 0.

func _process(dt: float) -> void:
	var real_dt := dt/maxf(Engine.time_scale,.01)
	var speaking := (radio_active() and not frozen) or menu_voice.playing
	radio_mix = lerpf(radio_mix,1. if speaking else 0.,1.-exp(-real_dt*(16. if speaking else 2.8)))
	# Duck pickup chains and sustained engines under speech. Keep warnings clear.
	AudioServer.set_bus_volume_db(pickups_bus,-5.-12.*radio_mix)
	bed = lerpf(bed,bed_goal,1.-exp(-real_dt*6.))
	# Her quiet lines over the sea need more room than a race call.
	var duck := 7. if radio_key in [&"ln_x_six",&"radio_12",&"seat_dawn",&"passenger",&"ln_x_yes",&"ln_x_yes_loud",&"radio_11"] else 3.
	if tail_left>0.:
		tail_left=maxf(0.,tail_left-real_dt)
		fading_tail.volume_linear=tail_volume*smoothstep(0.,.32,tail_left)
		if tail_left<=0.: fading_tail.stop()
	if fade_time<fade_length:
		fade_time = minf(fade_length,fade_time+real_dt)
		var t := fade_time/fade_length
		if rephrasing:
			t=smoothstep(0.,1.,t)
			if t>=1.: rephrasing=false
		deck_gain[current] = lerpf(mix_start[current],1.,sin(t*PI*.5))
		deck_gain[1-current] = mix_start[1-current]*cos(t*PI*.5)
		if t>=1. and decks[1-current].playing: _halt(decks[1-current])
	for i in 2:
		var deck := decks[i]
		if deck.playing:
			var trim := -3. if deck.get_meta("sound")==&"menu" else -1.
			deck.volume_db = trim+linear_to_db(maxf(.0001,deck_gain[i]*bed))-duck*radio_mix-(0. if showcase else drop*6.+veil*9.)
	drop=maxf(0.,drop-real_dt)
	if frozen: return
	if weather>.001: play_loop(&"downpour")
	rainfall = move_toward(rainfall,weather,real_dt*1.7)
	if loops[4].playing:
		loops[4].volume_db = -11.+linear_to_db(maxf(.0001,rainfall))
		if rainfall<=.0001: _halt(loops[4])
	road_volume = move_toward(road_volume,1. if road_on else 0.,real_dt*5.)
	# An unloaded rev can borrow the jet sound without starting a nitro segment.
	var jet_level:=maxf(boost_goal,idle_burn*.53)
	if jet_level>0. and not loops[2].playing:
		_play(loops[2],&"boost",-72.,1.,0.,true)
	boost_amp = move_toward(boost_amp,jet_level,real_dt*(14. if jet_level>0. else 7.5))
	if loops[0].playing:
		var fade := linear_to_db(maxf(.0001,road_volume))-2.5*radio_mix
		loops[0].pitch_scale = .77+.86*fast+.16*rush-.38*flow_bass+.13*launch_air+.69*idle_load
		loops[1].pitch_scale = .85+.18*fast+.17*slip_air+.22*launch_air+.28*flow_bass
		loops[0].volume_db = -80. if wind_only else -14.+fast*9.+rush*1.7+fade+1.7*flow_bass+5.*idle_load
		loops[1].volume_db = -13. if wind_only else -39.+fast*25.+rush*2.+fade+3.*slip_air+3.*launch_air-2.*flow_bass
		if not road_on and road_volume<=0.:
			_halt(loops[0])
			_halt(loops[1])
	if loops[2].playing:
		loops[2].volume_db = -80. if wind_only else -7.+linear_to_db(maxf(.0001,boost_amp))-3.*radio_mix
		if boost_amp<=0. and boost_goal==0.: _halt(loops[2])
	# One continuous skid, including tier changes and long corners.
	var skid := loops[5]
	if drift_goal>0. and not skid.playing: play_loop(&"drift_charge")
	drift_amp = move_toward(drift_amp,drift_goal,real_dt*8.)
	if skid.playing:
		skid.volume_db = -11.+linear_to_db(maxf(.0001,drift_amp))-4.*radio_mix
		if drift_amp<=0.: _halt(skid)

func on_event(kind: StringName, source_id: StringName, _s: float, _x: float, value: float, style:=&"", side:=0.) -> void:
	match kind:
		&"reset":
			tier = 1.
			drop=0.
		&"reward":
			if source_id in [&"near",&"shift_near"]:
				play_once(&"scrape",-3.)
				if side!=0.: play_once(&"edge_left" if side<0. else &"edge_right",-3.)
			if source_id==&"kill" and style==&"dash":
				play_once(&"edge_left" if side<0. else &"edge_right",3.)
			if source_id==&"slam" or (source_id==&"kill" and style==&"ram"):
				play_once(&"landing",3. if source_id==&"slam" else 1.)
			if source_id in [&"near",&"shift_near",&"kill",&"slam"]:
				play_once(&"strike_synth",-4. if source_id==&"kill" and style==&"slam" else 3.)
			match source_id:
				&"kill": play_once(&"detonate",-4. if style==&"slam" else 0.)
				&"shift_near",&"apex",&"upper": play_once(&"reward_near")
				&"tide": play_once(&"reward_near",-5.)
				&"cargo",&"air": play_once(&"reward_cell",1.)
				&"slam",&"armed": play_once(&"resonate")
				_: play_once(StringName("reward_"+String(source_id)))
		&"warning":
			if source_id==&"laser": play_loop(&"warning_laser")
			else: play_once(&"warning_patrol")
		&"pass":
			# Each warning ends at sweep onset. The next arch can already be armed.
			if source_id==&"laser" and loops[3].playing and not road_on: stop(&"warning_laser")
		&"damage":
			drop=.58
			play_once(&"damage")
		&"crash",&"turn",&"approach",&"depleted": play_once(kind)
		&"sweep":
			stop(&"warning_laser")
			play_once(&"sweep")
		&"combo":
			if value>tier: play_once(&"combo")
			tier = value
		&"boost_start":
			play_once(&"boost_start")
			play_loop(&"boost")
		&"boost_end": stop(&"boost")

func shutdown() -> void:
	set_process(false)
	if fading_tail: fading_tail.stop()
	radio.stop()
	radio.stream = null
	stop_menu_voice()
	menu_voice.stream = null
	for pool in [shots,loops,decks]:
		for p: AudioStreamPlayer in pool:
			p.stop()
			p.stream = null
	sounds.clear()

func finish_capture() -> void:
	# MovieWriter advances its audio driver only on rendered frames.
	shutdown()
	for i in 6: await get_tree().process_frame
	get_tree().quit()

func _exit_tree() -> void:
	shutdown()
	# Give the audio thread a final mix block to retire stopped playback refs.
	OS.delay_msec(85)
