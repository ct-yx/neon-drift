extends RefCounted
## Radio decisions live for one flight. Only a completed chapter contributes
## a route or a bet to the next one. Timing is based on approach, not playback FPS.
const Track = preload("res://scripts/track.gd")
const NONE := 2
# The first-chapter "recording" bit was written for a human navigator on her last
# shift. Lan is the craft now, and the opening airdrop always takes its window.
const RECORDING := true
var g
var chapter := -1
var memory := {}
var trip := preload("res://scripts/last_trip.gd").new()
var jokes := {}
# Times tonight the driver went against her call. Retries keep the count.
var defiance := 0
var heard := {}
var failure := -1.
var failure_kind: StringName
var attempts := 0
var quiet := 0.
var free_idle := 0.
var parked: RefCounted
var games:=preload("res://scripts/parked_games.gd").new()
var choices: RefCounted
var supplies: RefCounted
const OuterRadio=preload("res://scripts/outer_radio.gd")
var outer:=OuterRadio.new()
var outer_trip:Array[int]=[]
const DriveBanter=preload("res://scripts/drive_banter.gd")
var banter:=DriveBanter.new()
const RadioAnswers=preload("res://scripts/radio_answers.gd")
var answers:=RadioAnswers.new()
const RaceRadio=preload("res://scripts/race_radio.gd")
var live:=RaceRadio.new()
var bump_history:={} # Keep each driver's recent lines across restarts and chapters.
const SceneRadio=preload("res://scripts/scene_radio.gd")
var scene_calls:=SceneRadio.new()
const ImpactRadio=preload("res://scripts/impact_radio.gd")
const Temper=preload("res://scripts/temper.gd")
var temper:=Temper.new()
var impacts:=ImpactRadio.new()
var damage_age := 0.
var last_shield := 3
var priority := 0
var response := -1.
var pressed := 0.
var acknowledged := false
var plan := NONE
var chosen := NONE
var committed_at := -1.
var merged_at := -1.
var veering := 0.
var bridge_shield := 0
var lost_lead := false
var gaps_called := {}
var gap_front := -1.
var upper_exit_at := -1.
var clean := false
var starting_rank := 0
var repairs := 0
var gates := 0
var parts := false
var surplus_at := -1.
var rolling_at := -1.
var yield_time := 0.
var let_yan_by := false
var past_wreck := -1.
var shot_wave := -1
var shot_prompt: StringName
var shot_held := false
var early_hit := -1.
var upper := false
var wager := 0
var wager_announced := false
var hurdles := 0
var hurdle_at := -INF
var tunnel_hits := -1
var slip := 0.
var borrowed := -20.
var leading := 0.
var last_rank := 0
var last_miss: StringName
var stopped := 0.
var recorded: StringName
# Evidence belongs to this attempt until complete(). A crash rolls it back.
var passed_ramp := false
var counting := false
var boost_at := -1.
var jump_start := false
var count_until := -1.
var bean_reply_at := -1.
var sprint_rank := 0
var board_beat := 0
var nudge_end := -1.
var board_tail: StringName
var echo_presses := 0
var echo_edge := -1.
var echo_down := false
var seat_press := -1.
var credits_press := -1.
var recap: StringName
var brief_wave := -1
var bluff := NONE # Spoken side. The lit courier is on the opposite deck.
var ring_wave := -1
var ring_reply: StringName
var ring_delay := 0.
var tape_side := 0
var tape_hold := 0.
var tape_ready := false
# Driving lessons are per device, not per retry or chapter.
var lessons := {}
# Repeat a missed introduction at the next occurrence, never on a timer.
# Keep it across chapter changes and retries, clear it for a new trip.
var introduced := {}

func new_flight() -> void:
	defiance=0
	outer_trip.clear()
	trip=preload("res://scripts/last_trip.gd").new()
	games=preload("res://scripts/parked_games.gd").new()
	memory.clear()
	jokes.clear()
	introduced.clear()
	failure = -1.
	attempts = 0

func begin(game) -> void:
	g = game
	temper = Temper.new()
	trip.begin(g)
	chapter = g.story.chapter if g.story.active and not g.story.link else -1
	heard.clear()
	parked=preload("res://scripts/parked_radio.gd").new()
	games.leave()
	choices=preload("res://scripts/radio_choices.gd").new()
	supplies=preload("res://scripts/radio_run.gd").new()
	supplies.begin(self)
	outer=OuterRadio.new()
	outer.begin(g)
	var rest:=banter.rest
	banter=DriveBanter.new()
	answers=RadioAnswers.new()
	live=RaceRadio.new()
	scene_calls=SceneRadio.new()
	impacts=ImpactRadio.new()
	banter.begin(g)
	banter.rest=rest
	quiet = 0.
	free_idle = 12.
	damage_age = 99.
	last_shield = g.arcade.shields
	priority = 0
	response = -1.
	pressed = 0.
	acknowledged = false
	plan = NONE
	chosen = NONE
	committed_at = -1.
	merged_at = -1.
	veering = 0.
	lost_lead = false
	gaps_called.clear()
	gap_front = -1.
	upper_exit_at = -1.
	g.vistas.river.guide_side = NONE
	clean = false
	upper = false
	wager = 0
	wager_announced = false
	hurdles = 0
	hurdle_at = -INF
	parts = false
	surplus_at = -1.
	rolling_at = -1.
	yield_time = 0.
	let_yan_by = false
	past_wreck = -1.
	shot_wave = -1
	shot_prompt = &""
	shot_held = false
	early_hit = -1.
	tunnel_hits = -1
	slip = 0.
	borrowed = -20.
	leading = 0.
	stopped = 0.
	recorded = &""
	passed_ramp = false
	counting = false
	boost_at = -1.
	jump_start = false
	count_until = -1.
	bean_reply_at = -1.
	sprint_rank = 0
	echo_presses = 0
	echo_edge = -1.
	echo_down = false
	seat_press = -1.
	credits_press = -1.
	recap = &""
	brief_wave = -1
	bluff = NONE
	ring_wave = -1
	ring_reply = &""
	ring_delay = 0.
	tape_side = 0
	tape_hold = 0.
	tape_ready = false
	last_rank = g.traffic.rank
	last_miss = &""

func complete() -> void:
	trip.complete(self)
	supplies.complete(self)
	if chapter==0:
		if clean and chosen!=NONE: memory.route = chosen
		memory.answered = acknowledged
		memory.unanswered = heard.has(&"mic") and response<0. and pressed==0. and not heard.has(&"mic_no")
		memory.followed = clean and chosen!=NONE and chosen==plan
		memory.loud = heard.has(&"mic_loud")
		memory.briefed = memory.get("briefed",false) or heard.has(&"radio_01")
		memory.report = heard.has(&"report_first")
		memory.take = recorded
		memory.lap_flub = String(recorded).begins_with("lap_") and chosen!=plan
		memory.missed_drop = choices.skipped_drop
		memory.ignored = int(clean and plan!=NONE and chosen!=NONE and chosen!=plan)
	if chapter==1:
		memory.bet = wager
		memory.followed = memory.get("followed",false) and upper and upper_exit_at>=0. and (heard.has(&"upper_call") or heard.has(&"retake") or heard.has(&"radio_03"))
		memory.under = heard.has(&"take_under")
		if passed_ramp: memory.ignored=memory.get("ignored",0)+1
	if chapter==2:
		memory.followed = memory.get("followed",false) and (heard.has(&"count_good") or heard.has(&"count_heard") or heard.has(&"count_echo")) and not jump_start
	if chapter==2 and (heard.has(&"count_jump") or heard.has(&"count_before") or heard.has(&"count_brake")):
		memory.ignored=memory.get("ignored",0)+1
	if chapter==2 and tunnel_hits>=0:
		memory.clean_tunnel = g.arcade.hits==tunnel_hits
		memory.low_shield = g.arcade.shields<3
	if g.story.link and g.story.chapter==2:
		# The city laser result is now a whole race old. The most recent
		# laser gates are the ones in the intercity corridor.
		memory.clean_tunnel = g.arcade.hits==0
		memory.low_shield = g.arcade.shields<3
	if chapter==3:
		memory.bluffed=bluff!=NONE and chosen!=NONE
		memory.cover=heard.has(&"cover_l") or heard.has(&"cover_r")
		memory.corrected=heard.has(&"corrected")
	failure = -1.
	attempts = 0

# Count from the action itself, including the navigator's reaction time.
const REACTION_WINDOW:=1.

func can_cut_chatter() -> bool:
	# Use the same sentence boundary as the subtitles. The deadline matters,
	# but the pep talk that follows can give way to the driver.
	if Audio.radio_key==&"last_race": return Audio.radio_left<=0.
	return priority==0 or Audio.radio_key in [&"report_first",&"gold_ok"]

func can_react() -> bool:
	# Keep a short breath after a complete call instead of waiting out the
	# whole 420 ms gap reserved for the next ordinary transmission.
	return can_cut_chatter() or (Audio.radio_left<=0. and quiet<=.25)

func say(id:StringName, interrupt:=false, playback:=false, reaction:=false) -> bool:
	if not playback and g and not g.demo:
		if g.controls.touch and id in [&"start_key",&"mic_key",&"fight_key",&"drift_key"]: return false
		if g.profile.settings.difficulty>0 and id in [&"left",&"left_short",&"right",&"right_short",&"take_one",&"take_start",&"count_four"]: return false
	if not playback and not _position_matches(id): return false
	if not interrupt and (Audio.radio_left>0. or quiet>0.) and not (reaction and can_react()): return false
	if not Audio.sounds.has(id): return false
	# Leave the finish itself clear. Never cut a late aside in half to read the board.
	if (chapter in [0,1,2,3] or g.story.link) and g.phase==g.Phase.RUNNING and not interrupt and not (chapter==3 and bluff!=NONE and chosen!=NONE) and id!=&"idle_finish":
		var left:float=g.story.offset+Track.Book.FINISH-g.distance
		if left<1300.:
			var cap:=maxf(g.speed,g.arcade.FLOW_SPEED)
			# Even FLOW takes time to accelerate out of the merge.
			var rise:=minf(left/cap,(cap-g.speed)/186.)
			var eta:float=(left+.5*rise*(cap-g.speed))/cap
			if eta+.43<Audio.sounds[id].get_length(): return false
	Audio.speak(id)
	trip.cue(id)
	if playback: answers.cancel()
	else: answers.hear(self,id)
	heard[id] = true
	priority = 1
	# These takes are two breaths in the same transmission. Player answers,
	# where available, decide the second half.
	var linked:=id in [&"retake",&"upper_call",&"radio_03",&"laser_clean",&"laser_rough"] or (chapter==1 and id==&"pack_draft")
	quiet = Audio.radio_left+(.14 if linked else .42)
	free_idle = maxf(free_idle,quiet+10.)
	print("TOWER ",id," ch=",chapter+1," s=",roundi(g.distance)," t=",snappedf(g.elapsed,.01)," length=",snappedf(Audio.radio_left,.001)," frame=",Engine.get_process_frames())
	return true

func once(id:StringName) -> bool:
	return not heard.has(id) and say(id)

# Recheck at the microphone, after the current frame's passes. Finish calls
# and post-race memories use the frozen board, never the coast-down order.
func _position_matches(id:StringName) -> bool:
	if String(id).begins_with("play_up") or String(id).begins_with("play_down"):
		var place:=String(id).right(1).to_int()
		if place>0: return g.story.active and g.traffic.rank==place
	match id:
		&"report_first",&"wet_race",&"riff_lead",&"lead",&"pass",&"live_lead",&"live_retake",&"live_spray",&"live_mirror",&"live_gap",&"miles_lens_first",&"miles_lens_first_v2",&"miles_lens_first_v3":
			return g.story.active and g.traffic.rank==1
		&"live_second",&"live_lost",&"answer_still_second": return g.traffic.rank==2
		&"live_third": return g.traffic.rank==3
		&"live_fourth",&"live_out": return g.traffic.rank==4
		&"idle_pass": return g.traffic.rank==6
		&"middle_lost",&"riff_yield_a",&"riff_yield_b",&"riff_yield_c",&"guide_calm":
			return g.traffic.rank>1
		&"riff_yield_d": return g.traffic.rank==2
		&"answer_keep_tail",&"answer_leave_tail",&"answer_find_tail":
			var target=answers.target
			if g.traffic.rank<=1 or not target or not outer._racing(target) or target.s<=g.distance: return false
			if id==&"answer_leave_tail": return not g.traffic.drafting
			return g.traffic.drafting and g.traffic.draft_source==target
		&"ling_answer_lift": return g.traffic.rank<6 and outer._racing(g.traffic.rivals[0]) and g.traffic.rivals[0].s<g.distance
		&"middle_pass": return starting_rank>g.traffic.rank
		&"middle_ok": return starting_rank==g.traffic.rank and not lost_lead and starting_rank<6
		&"pack_draft",&"riff_empty_b": return g.traffic.can_suggest_draft(g.distance,g.speed)
		&"tail",&"riff_tail_a",&"riff_tail_c",&"riff_tail_d",&"live_invite":
			return g.traffic.can_suggest_draft(g.distance,g.speed,true)
	return true

# Unlike chapter hints these exchanges survive a retry in the same trip.
# Claim a line only when it actually goes on air. Damage can cut it short.
func _banter(id:StringName,reaction:=false) -> bool:
	if Audio.showcase or jokes.has(id) or not say(id,false,false,reaction): return false
	jokes[id]=true
	# One-shot lines can still be steering instructions or critical warnings.
	if id not in [&"drain_l",&"drain_r",&"gate_follow",&"drop_again_l",&"drop_again_r",
			&"freight_left",&"freight_right",&"patch_mid",&"patch_air",&"bluff_wait_l",&"bluff_wait_r",
			&"spare_used",&"spare_used_again",&"wing_l",&"wing_r",&"shot_hold",&"shot_center",&"shot_ready",&"shot_now"]:
		priority=0
	return true

func check_in() -> void:
	# Pause > restart during the recording is a reply, too. Never do this
	# on a crash retry or carry a joke over to a newly selected campaign.
	if jokes.has(&"take_one") and not jokes.has(&"take_again"):
		jokes[&"take_again"]=true
		if say(&"take_again",true): heard[&"radio_01"]=true
	else: say(&"check_in",true)

func _control(lesson:String) -> StringName:
	return StringName(lesson+("_pad" if g.pad else "_key"))

func start_prompt() -> void:
	if g.demo or Input.is_action_pressed("gas"): return
	var key:=_control("start")
	if not lessons.has(key) and say(key):
		lessons[key]=true
		# The countdown runs before the driving clock. Audio.radio_left
		# already protects the live transmission after launch.
		quiet=0.

func _drift_prompt(s:float) -> void:
	if g.demo or chapter not in [0,-1]: return
	var key:=_control("drift")
	if lessons.has(key): return
	if g.pilot.bank_time>0.:
		lessons[key]=true
		return
	if not g.throttle or g.speed<68. or g.pilot.air>.2 or damage_age<3.: return
	if g.elapsed<8. or quiet>0. or Audio.radio_left>0. or response>=0.: return
	# Her reply to the way he pulled away comes first. The lesson can wait.
	if parked.stunts.departure!=&"": return
	if chapter==0 and (not heard.has(&"radio_01") or s+g.speed*4.1>6730.): return
	if _approaching_event(4.): return
	var track=g.road.course
	if absf(track.curvature(s))>.25*Track.MAX_CURVATURE: return
	if absf(track.curvature(s+g.speed*2.))<.52*Track.MAX_CURVATURE: return
	if say(key): lessons[key]=true

func _aside(id:StringName) -> bool:
	if _approaching_event(4.): return false
	if jokes.has(id) or attempts>=2 or g.arcade.flow_left>0. or damage_age<3.: return false
	if g.hud.jump_window()<3. or g.arcade.shields==0: return false
	# Story chapters react like the open road. The plot keeps its windows.
	var window:bool=(chapter==1 and id in [&"convoy",&"pass"] and g.distance>=14800. and g.distance<=15800.) \
		or (chapter==3 and id==&"water" and g.distance>=32400. and g.distance<=33200.)
	if chapter==4: return false
	if not window:
		if free_idle>0.: return false
		if chapter>=0 and not banter._room(self,id,true): return false
	if not say(id): return false
	jokes[id] = true
	priority = 0
	free_idle = 22.
	return true

func story_cue(n:int) -> void:
	if n==13:
		failure = g.distance
		failure_kind = g.arcade.damage_source
		attempts += 1
		if attempts<=2: say(&"radio_13" if attempts==1 else &"lost",true)
		else: Audio.silence()
		return
	if attempts>0 and n in [1,3,4,5,7]:
		if attempts==1: say(&"boss_retry" if n==7 else &"retry")
		return
	if n==8 and attempts>0: return
	if n==8 and not g.demo:
		say(_control("fight"),true)
		return
	if n==3 and memory.has("answered"):
		var flub:bool=memory.get("take",&"") in [&"take_middle",&"take_right",&"take_repair",&"take_stop",&"fake_middle",&"fake_right"]
		say(&"retake" if flub or memory.get("lap_flub",false) else &"upper_call")
		return
	if n==5 and memory.has("clean_tunnel") and (memory.clean_tunnel or (memory.low_shield and g.arcade.shields==3)):
		say(&"laser_clean" if memory.clean_tunnel else &"laser_rough")
		return
	if n==7 and introduced.has(g.events.OMEN):
		say(&"omen_back",true)
		return
	if say(Audio.RADIO[n-1],true) and n==1:
		# A chapter retry must not erase the conversation at the start of the night.
		memory.briefed=true

func _board_result(row:Dictionary) -> Array:
	var options:=[]
	var route:Dictionary=trip.current
	if chapter==1 and route.has("order") and route.has("fork") and route.fork!=route.order and route.get("high",true)==false:
		options.append("icey")
	var best:Dictionary=(g.profile.link_records if g.story.link else g.profile.records)[row.chapter]
	var faster:bool=row.previous.has("time") and row.time<row.previous.time and best.get("time")==row.time
	if row.rank==1 and faster: options.append("win_pb")
	if row.rank==1 and row.standings.size()>1 and row.standings[1].remaining>=5000.:
		options.append("gap")
	if faster: options.append("pb")
	if row.previous.has("points") and row.points>row.previous.points and best.get("points")==row.points:
		options.append("points")
	options.append(["win","second","third","fourth","back","back"][row.rank-1])
	return options

func open_board() -> void:
	board_beat=0
	nudge_end=-1.
	board_tail=&""

# The driving tick stops on the standings page, including its normal radio cooldown.
func standings_idle(dt:float) -> void:
	quiet=maxf(0.,quiet-dt)
	if board_beat>=3 or g.demo or g.story.auto or g.story.preview>0. or not trip.audible(): return
	if Audio.radio_left>0. or Audio.menu_left>0.: return
	var row:Dictionary=g.story.pending
	if row.get("rank",0) not in [1,2,3,4,5,6]: return
	g.ui.idle+=dt
	if g.ui.idle<[13.,23.,40.][board_beat]: return
	if board_beat==2 and g.ui.age<minf(row.time+4.,150.): return
	var options:Array
	match board_beat:
		0: options=_board_result(row)
		1:
			options=["go","next"]
			if not g.story.link: options.push_front(["wind","port","prism","dawn"][row.chapter])
		2:
			options=["sit","save"]
			if g.ui.age>row.time: options.push_front("long")
	board_beat+=1
	g.ui.idle=0.
	for suffix in options:
		var id:=StringName("riff_board_"+suffix)
		if g.profile.drive_lines.has(id) or not say(id): continue
		if board_beat==2: nudge_end=g.ui.age+Audio.radio_left
		if board_beat==3: board_tail=id
		g.profile.drive_lines[id]=true
		g.profile.save()
		return

func departure() -> String:
	if nudge_end<0. or not trip.audible() or g.story.auto or g.demo: return ""
	if g.ui.age<nudge_end-.22: return "cut"
	if g.ui.age<=nudge_end+2.: return "fast"
	if g.ui.age<nudge_end+15.: return ""
	if Audio.radio_key==board_tail and Audio.radio_left<=0.:
		match board_tail:
			&"riff_board_sit": return "water"
			&"riff_board_long": return "long"
			&"riff_board_save": return "save"
	return "slow"

func grid_reply(kind:String) -> void:
	if kind.is_empty() or not trip.audible() or g.demo or g.story.auto or Audio.radio_left>0. or Audio.menu_left>0.: return
	for suffix in ["","_b","_c"]:
		var id:=StringName("riff_depart_"+kind+suffix)
		if g.profile.drive_lines.has(id) or not Audio.sounds.has(id): continue
		if Audio.call_length(id)>g.Book.GRID_SECONDS+50./60.-.1: continue
		if not say(id): return
		quiet=0.
		g.profile.drive_lines[id]=true
		g.profile.save()
		return

func finish_line() -> void:
	if Audio.showcase or heard.has(&"classified"): return
	var row:Dictionary=g.story.pending
	var link:bool=g.story.link
	var city:int=g.story.chapter if link else chapter
	if not row.has("rank") or row.chapter!=city or city not in [0,1,2,3]: return
	var place:int=row.rank
	var prefix:String=["wind_","port_","prism_","dawn_"][city] if link else ["grid_","haul_","uv_","rain_"][city]
	var call:=StringName(prefix+str(place))
	if chapter==3 and place==1: call=&"radio_06"
	var wins:=0
	var places:Array=g.story.places
	for i in range(places.size()-2,-1,-1):
		if places[i]!=1: break
		wins+=1
	var special:StringName=&""
	if wins==7 and place in [1,2]:
		special=&"line_perfect" if place==1 else &"line_broke"
	elif place==1 and wins==3:
		special=&"line_sweep" if places.size()==4 else &"line_four"
	elif place==1 and wins==2: special=&"line_triple"
	elif place==1 and wins==1: special=&"line_twice"
	elif place==1 and places.count(1)==2: special=&"line_again"
	elif chapter==3 and let_yan_by and place==1: special=&"rain_return"
	elif chapter==3 and let_yan_by and place==2 and not row.get("won",true) and heard.has(&"yan_chases"): special=&"rain_yield"
	elif place==1 and parked.lost_field: special=&"idle_comeback"
	elif place==2 and parked.gifted: special=&"idle_gift"
	elif place==1:
		if sprint_rank>1: special=&"line_snatch"
		elif places.size()>=2 and places[-2]==6: special=&"line_back"
	elif place==2:
		var first:=INF
		for opponent in g.traffic.rivals:
			first=minf(first,opponent.finish_time)
		var gap:float=g.traffic.player_finish-first
		if gap>0. and gap<.0995: special=&"line_close"
		elif sprint_rank==1: special=&"line_lost"
	if special!=&"" and not jokes.has(special):
		call=special
	if say(call,true):
		jokes[call]=true
		heard[&"classified"]=true

func prepare_summary(previous_time:float,previous_best:int) -> void:
	if Audio.showcase or g.story.auto or g.story.preview>0. or g.story.first!=0 or g.story.preview_link: return
	if g.story.rows.size()!=Track.Book.COUNT or g.eclipse.death<g.eclipse.ROLL: return
	if previous_time>0. and roundi(g.story.seconds*100.)<roundi(previous_time*100.):
		recap=&"best_clock"
	elif previous_best>0 and g.story.total>previous_best: recap=&"best_score"
	elif g.eclipse.missed==0 and g.eclipse.hp==0: recap=&"clean_rings"

func summary_line() -> void:
	if recap!=&"" and g.ui.age>=.75:
		say(recap,true)
		recap=&""

func missed(reason:StringName) -> void:
	if choices.miss(self,reason):
		last_miss=reason
		return
	if ring_wave==g.eclipse.wave and ring_wave>=0 and reason==&"miss_ring":
		ring_reply=&"bad_call"
		ring_delay=.84
		last_miss=reason
		return
	if reason==last_miss and not g.demo and g.eclipse.wave>=0 and reason in [&"miss_hold",&"miss_center"] and not jokes.has(&"spotter"):
		shot_wave=g.eclipse.wave+1
		shot_prompt=&"shot_center" if reason==&"miss_center" else &"shot_ready"
		if reason==&"miss_hold" and shot_held and Input.is_action_pressed("thrust"): shot_prompt=&"shot_hold"
	elif reason==last_miss and once(reason) and reason==&"miss_ring":
		brief_wave=g.eclipse.wave+1
	elif reason in [&"miss_ring",&"miss_hold"]:
		scene_calls.offer(self,&"missring" if reason==&"miss_ring" else &"miss",3)
	last_miss = reason

func sign_off() -> void:
	# During the ending the flight clock has stopped. Only the audio player
	# still advances, so the previous transmission's flight timer is stale.
	if Audio.radio_left>0.: return
	quiet = 0.
	if trip.followed() and trip.changed_course() and trip.current.get("high")==false:
		if trip.play(self,&"lap_finish"): return
	# The seawall comes first. The bridge recording is the lightest callback.
	if memory.get("report",false): say(&"signoff")
	elif memory.get("bet",0)!=0: say(&"drink" if memory.bet>0 else &"drink_owed")
	elif memory.get("under",false): say(&"outtake")
	elif memory.get("take",&"")==&"take_left": say(&"keep_clean")
	elif memory.get("take",&"")!=&"": say(&"keep_take")
	elif memory.get("answered",false): say(&"reply_end")
	elif memory.get("briefed",false): say(&"clear_run")

func event(kind:StringName,source:StringName,value:=0.) -> void:
	if g==null or (g.demo and not g.story.active): return
	if kind==&"bump":
		if g.story.active and not g.demo: live.bump(self,int(value),source)
		return
	scene_calls.event(self,kind,source,value)
	var a = g.arcade
	answers.event(g,kind,source,value)
	var repaired:bool=kind==&"damage" and g.elapsed-banter.repair<3.8
	banter.event(kind,source)
	if g.story.active and chapter!=4: live.event(self,kind,source)
	if kind==&"clip":
		if source==&"hurdle":
			hurdles+=1
			hurdle_at=g.elapsed
		impacts.contact(self,kind,source)
	if kind==&"lance":
		last_miss = &""
		if ring_wave>=0 and g.eclipse.wave==ring_wave:
			ring_reply=&"admit" if memory.get("cover",false) else &"no_tricks"
			ring_delay=.88
		if shot_wave>=0 and shot_wave==g.eclipse.wave and jokes.has(&"spotter"):
			if g.eclipse.hp not in [0,1,3,6] and not g.eclipse.finish:
				if not heard.has(&"shot_now"): early_hit=g.elapsed+.63
				elif Audio.radio_key==&"shot_now" and trip.audible() and not Audio.radio_text.is_empty():
					choices.later(self,&"answer_shot",.56)
			shot_wave=-1
		elif g.eclipse.wave==choices.solo_wave and heard.has(&"ring_doubt") and g.eclipse.hp not in [0,1,3,6]:
			choices.later(self,&"ring_solo",.75)
		elif g.eclipse.hp==8 and g.eclipse.missed>0: once(&"first_hit")
		return
	if kind==&"damage":
		choices.pending=&""
		var previous := damage_age
		damage_age = 0.
		last_shield = a.shields
		if source==&"hurdle": hurdles+=1
		if chapter==1 and committed_at>=0. and g.elapsed-committed_at<1.: passed_ramp=false
		if chapter==2: counting=false
		if chapter==4:
			ring_reply=&""
			early_hit=-1.
			shot_held=false
		if chapter==3 and yield_time>0.: yield_time=0.
		if chapter==0 and chosen!=NONE and g.distance<Track.JOIN: clean = false
		if can_cut_chatter():
			Audio.silence()
			quiet = 0.
		if source==&"wing": supplies.wing_hit=true
		impacts.pending=false
		if a.destroyed or supplies.rescue(self): return
		if chapter!=4:
			if a.shields==0 and not heard.has(&"last"): say(&"last",true)
			elif banter.enabled:
				if a.shields>0: impacts.contact(self,kind,source,0.,repaired)
			elif source==&"laser" and previous<7.: once(&"laser_help")
			elif previous<4. and chapter!=2: once(&"hit")
		return
	if chapter==4:
		if kind==&"reward" and source==&"armed": shot_held=Input.is_action_pressed("thrust")
		return
	if kind==&"reward":
		if source==&"upper": outer.gate(g.distance)
		# A full repair pad pays only the charge that actually fits in the tank.
		if source==&"surplus" and value>0. and chapter==0 and chosen==1 and g.distance<Track.JOIN:
			surplus_at=g.elapsed
		if source==&"kill" and last_shield<a.shields and chapter==0 and plan==1 and chosen==-1:
			parts = true
		if last_shield==0 and a.shields>0 and not parts:
			if supplies.patch_lost and source==&"repair":
				supplies.patch_lost=false
				choices.pending=&""
				choices.later(self,&"patch_late",.81)
			else: once(&"comeback")
		if g.story.link and source==&"surplus" and value>=8. and g.distance>5200. and g.distance<7850. and damage_age>4.:
			choices.later(self,&"patch_spare",.93)
		last_shield = a.shields
		match source:
			&"kill": _aside(&"slam" if g.pilot.impact_style==&"slam" else &"kill")
			&"near": _aside(&"near")
			&"shift_near": _aside(&"shift")
	elif kind==&"scrape":
		if source==&"rail" and not _aside(&"rail_again" if jokes.has(&"rail") else &"rail"):
			impacts.contact(self,kind,source,value)
	elif kind==&"launch" and chapter==1: _aside(&"convoy")

func _needs_intro(e) -> bool:
	if introduced.has(e.kind): return false
	# A PACK is a stretch of road, not proof there's anyone ahead.
	return e.kind!=g.events.PACK or g.traffic.can_suggest_draft(g.distance,g.speed)

func _approaching_event(seconds:float,min_speed:=80.) -> bool:
	for e in g.events.schedule:
		if e.end()<g.distance or not _needs_intro(e): continue
		return e.start-g.distance<seconds*maxf(min_speed,g.speed)
	return false

# Seconds to a visual reference. The truck starts moving at its lead
# distance, the gems come into view later. Use the corrected live anchor.
const SIGHT_LEAD:=1.45
const ACTION_LEAD:=1.85

func pace() -> float:
	return g.speed/g.road.course.metric(g.distance,g.pilot.lateral)

func preview(ahead:float,visible_at:float,line:StringName) -> bool:
	if g.speed<32. or ahead<=0.: return false
	var v:=pace()
	return ahead<=visible_at+v*SIGHT_LEAD and ahead<=v*(Audio.call_length(line)+ACTION_LEAD)

func traffic_ready(kind:StringName,line:StringName,side:=NONE) -> bool:
	for e in g.traffic.actors:
		if not e.active or e.grid>=0 or e.resolved or e.touched or e.launched: continue
		var ahead:float=e.anchor-g.distance
		if ahead<maxf(40.,g.speed*.77) or (side!=NONE and signf(e.x)!=side): continue
		match kind:
			&"gate":
				if not e.portal: continue
			&"truck":
				if e.kind!=&"hauler": continue
			&"deck":
				if not e.express_ramp: continue
			_:
				if not e.ramp_truck: continue
		# A spawned truck can still be hidden behind a crest. Use the
		# clear sightline checked by the director when placing the ramp.
		var reveal:float=e.lead
		if kind==&"gems": reveal=minf(reveal,g.flight.GEM_PREVIEW)
		elif kind in [&"truck",&"ramp"]: reveal=minf(reveal,Track.SIGHT_DISTANCE)
		if preview(ahead,reveal,line): return true
	return false

func _link_intro() -> void:
	var leg:int=g.story.chapter
	var id:StringName=Track.Book.LINK_CUES[leg]
	if heard.has(id) or g.elapsed<.35 or g.speed<32.: return
	var kind:StringName=[&"ramp",&"deck",&"gate",&"ramp"][leg]
	if traffic_ready(kind,id): once(id)

func _road_call(s:float) -> void:
	if g.story.link: return
	var road=g.events
	var e=road.active
	if e==null or g.speed<24. or damage_age<.75 or not _needs_intro(e): return
	if quiet>0. or Audio.radio_left>0. or Audio.showcase: return
	var ahead:float=e.start-s
	var speed:float=pace()
	var id:StringName
	match e.kind:
		road.TIDE:
			if ahead>minf(232.,speed*1.5) or e.end()-s<speed*1.25: return
			id=&"ride_glow"
		road.DROP:
			# The ferry can enter from the opposite side of the actual drop.
			if not road.carrier.broadcast or ahead>speed*ACTION_LEAD or e.end()-s<speed*.85: return
			id=&"drop_l" if road.carrier.lane<0. else &"drop_r"
		road.PACK:
			if ahead>minf(speed*ACTION_LEAD,maxf(90.,160.-g.speed*.55)) or e.end()-s<speed*1.25: return
			# Do not crowd the high-road instruction.
			if chapter==1:
				if heard.has(&"radio_03") or heard.has(&"upper_call") or heard.has(&"retake"): return
				if g.road.HIGH-s<g.road.HIGH_PREVIEW+speed*(SIGHT_LEAD+Audio.sounds[&"pack_draft"].get_length()+.18): return
			id=&"pack_draft"
		road.BRIDGE:
			if ahead>minf(480.,speed*ACTION_LEAD) or ahead<speed*.86: return
			id=&"lift_l" if e.side<0. else &"lift_r"
		road.FALL:
			if ahead>minf(460.,speed*ACTION_LEAD) or ahead< -90.: return
			id=&"fall_dive"
		road.RALLY:
			if ahead>minf(420.,speed*ACTION_LEAD) or ahead< -90.: return
			id=&"relay_mid"
		road.MIRROR:
			if not road.horizons.racers[0].visible or e.end()-s<speed*2.1: return
			id=&"mirror_twin"
		road.OMEN:
			if not road.horizons.phantom.visible or road.horizons.eclipse<.33 or ahead< -210.: return
			id=&"omen_center"
		road.GRID:
			if road.works.fade<.65 or ahead> -speed*.3 or e.end()-s<speed*1.9: return
			id=&"black_grid"
		road.PULSE:
			if not road.works.wave.visible or ahead>speed*ACTION_LEAD or ahead<speed*1.1: return
			id=&"pulse_l" if road.works.lane<0. else &"pulse_r"
		road.TITAN:
			if not road.works.titan.visible or ahead<speed*.85 or ahead>speed*ACTION_LEAD: return
			id=&"cargo_ship"
		_: return
	if say(id):
		introduced[e.kind]=id
		if e.kind==road.DROP: choices.begin_drop(e,id)
		if not g.check_id.is_empty():
			print("FIRST ",id," ahead=",roundi(ahead)," speed=",roundi(speed)," kind=",e.kind," frame=",Engine.get_process_frames())

# The warning is about a point on the road, not a rival whose position
# may change between attempts. Give bridge and first-encounter calls priority.
func _retry_marker(s:float,old:float) -> void:
	if failure<=0. or attempts==0 or chapter<0: return
	var warned:=heard.has(&"wreck_laser") or heard.has(&"wreck_ahead") or heard.has(&"retry_gap")
	if old<failure and s>=failure: past_wreck=g.elapsed
	if s>failure+36. and s<failure+560. and damage_age>1.:
		if not warned: once(&"retry_ok")
		elif past_wreck>=0. and g.elapsed-past_wreck>=.82 and damage_age>g.elapsed-past_wreck+1. and not _approaching_event(3.):
			_banter(&"wreck_clear")
		return
	if warned or failure_kind==&"gap" or g.speed<65. or damage_age<2. or _approaching_event(4.,g.arcade.FLOW_SPEED): return
	var eta:float=(failure-s)/g.speed
	if eta<2.65 or eta>3.85: return
	if chapter==0 and s>6400. and s<Track.JOIN: return
	if chapter==1:
		if s<13020.: return
		for gap:float in g.road.GAPS:
			if gap>s and gap-s<800.+g.speed*3.: return
	if chapter==3 and s>36500.: return
	_banter(&"wreck_laser" if failure_kind==&"laser" else &"wreck_ahead")

func step(dt:float,old:float) -> void:
	quiet = maxf(0.,quiet-dt/maxf(.01,Engine.time_scale))
	free_idle = maxf(0.,free_idle-dt)
	damage_age+=dt
	var s:float = g.distance
	if chapter==4:
		if not g.departed and g.eclipse.wave<0: parked.step(self,dt)
		elif parked.mic.state!=parked.mic.QUIET: parked.mic.step(self,dt,0,0,true)
		elif parked.stunts.busy(): parked.stunts.drive(self,dt)
		if g.eclipse.salvage>=0.:
			g.night.radio()
			scene_calls.step(self,old)
			return
		if g.eclipse.raid>=0. and g.eclipse.raid<.7: once(&"wing")
		if supplies.enabled:
			supplies.wing(self)
			supplies.report(self)
		_spotter()
		_blue_ring(dt)
		_brief_direction()
		choices.fight(self,dt)
		choices.deliver(self)
		scene_calls.step(self,old)
		return
	if (chapter>=0 or g.story.link) and sprint_rank==0 and s>=g.story.offset+Track.Book.FINISH-250.:
		sprint_rank=g.traffic.rank
	_road_call(s)
	temper.eyes(self)
	if chapter in [0,2]: _short_answer(s)
	if chapter in [0,1]: choices.drop(self,old)
	match chapter:
		0: _plaza(s,old,dt)
		1:
			_viaduct(s,old)
			_retake_stop(dt)
		2:
			choices.count(self,dt)
			_tunnel(s,old)
		3:
			_river(s,old)
			_watch_yan(dt)
			_wait_for_truth(dt)
		-1:
			if g.story.link:
				_link_intro()
			elif g.elapsed>=2. and g.elapsed<6.: once(&"free")
			if not g.story.link and g.profile.high>0 and g.arcade.score>g.profile.high: once(&"free_record")
	if not g.story.link and g.elapsed>95. and damage_age>22. and g.speed>60.: _aside(&"free_late")
	parked.step(self,dt)
	_retry_marker(s,old)
	choices.traffic(self,old)
	supplies.step(self,old,dt)
	choices.deliver(self)
	live.reply_to_bump(self)
	impacts.step(self)
	outer.step(self,old,dt)
	if g.story.active: g.night.radio()
	# A short call between the route decision and the outer challenge, or
	# before the next laser passage. Keep the countdown and road calls clear.
	if chapter==0 and s>=8750. and s<9610. and not _approaching_event(4.):
		_rival_call(&"chi_leads",&"chi_chases",10100.)
	elif chapter==2 and s>=24650. and s<26600. and not _approaching_event(4.8):
		_rival_call(&"zi_leads",&"zi_chases",27250.)
	_drift_prompt(s)
	if g.pilot.release==3: _aside(&"drift")
	if g.traffic.drafting:
		slip+=dt
		if slip>.55 and g.traffic.draft_source and g.traffic.draft_source.grid>=0:
			borrowed = g.elapsed
			live.towed=g.traffic.draft_source
		if slip>1.2 and g.traffic.can_suggest_draft(s,g.speed,true): _aside(&"tail")
	else: slip = 0.
	if g.traffic.rank==1:
		leading+=dt
		if leading>.7 and leading<1.6 and last_rank>1:
			if _aside(&"pass" if live.passed_tow(self) else &"lead"): last_rank = 1
	else:
		leading = 0.
		last_rank = g.traffic.rank
	banter.step(self,dt)
	answers.step(self,old,dt)
	if g.story.active: live.step(self,old,dt)
	scene_calls.step(self,old)
	temper.watch(self,dt)

func _plaza(s:float,old:float,dt:float) -> void:
	var a = g.arcade
	var unloading:bool=supplies.enabled and ((g.events.active and g.events.active.kind==g.events.DROP) or String(choices.pending).begins_with("freight_"))
	if not unloading and heard.has(&"check_in") and not heard.has(&"radio_01") and s>=Track.Book.FIRST_CELLS-282. and s<Track.Book.FIRST_CELLS+110.:
		if say(&"last_race"):
			heard[&"radio_01"]=true
			memory.briefed=true
	if not impacts.pending and not g.demo and attempts==0 and s>=Track.Book.FIRST_CELLS and s<5420. and heard.has(&"radio_01") and not heard.has(&"mic") and a.energy>=8. and a.mode!=&"manual" and not _approaching_event(4.3) and say(_control("mic")):
		heard[&"mic"]=true
		response = g.elapsed+Audio.radio_left
	if response>0. and (s>=6500. or damage_age<1. or not trip.audible() or Audio.radio_key not in [&"mic_key",&"mic_pad"]):
		response=-1.
	if response>0. and damage_age>2.:
		# Count the pilot's actual reply, not the automatic tail of the burst.
		var down:=Input.is_action_pressed("thrust")
		if a.mode==&"manual" and (pressed==0. or down): pressed+=dt
		if pressed>0. and g.elapsed>response+.7 and (not down or a.mode!=&"manual" or pressed>=1.):
			if not _approaching_event(4.) and say(&"mic_loud" if pressed>=1. else &"mic_yes"):
				acknowledged = true
				response = -1.
		elif pressed==0. and g.elapsed>response+3.:
			var span:=Audio.call_length(&"answer_mic")+.55
			if not g.demo and g.throttle and g.speed>32. and a.energy>0. and not _approaching_event(span) and s+pace()*span<6730.:
				once(&"answer_mic")
			response = -1.
	var eta:float = (Track.SPLIT-s)/maxf(g.speed,80.)
	# The demo skips the control lesson, leaving room before the second pickup.
	if RECORDING and attempts==0 and heard.has(&"radio_01") and plan==NONE and not heard.has(&"take_start") and g.speed>60.:
		if not unloading and (g.demo or s>5800.) and (6730.-s)/g.speed>2.85 and not _approaching_event(3.) and damage_age>1.5:
			say(&"take_start")
	if (g.demo or g.profile.settings.difficulty==0) and plan==NONE and s>=6730. and (eta<=8.9 or s>=7050.) and (eta>4.15 or (supplies.enabled and eta>1.84)):
		var gold:bool = a.shields>=2
		var guide:=&"gold" if gold else &"blue"
		if g.road.course.atrium and not introduced.has(g.events.PLAZA):
			guide=&"atrium_l" if gold else &"atrium_r"
		if eta<=4.15: guide=&"quick_gold" if gold else &"quick_blue"
		# He has been going against her all night. She still wants the gold bridge, so she says the opposite.
		if guide==&"gold" and defiance>=2 and Audio.sounds.has(&"ln_x_bluff"): guide=&"ln_x_bluff"
		memory.bluff_fork=guide==&"ln_x_bluff"
		# The fork outranks airdrop chatter once only seconds are left.
		var cut:bool=eta<=4.15 and String(Audio.radio_key).begins_with("freight_")
		if say(guide,cut):
			plan = -1 if gold else 1
			if g.road.course.atrium: introduced[g.events.PLAZA]=guide
	# Let her start the sentence, then let the steering finish it. Respect
	# the earlier navigation cue and keep the short warnings at high speed.
	if plan==-1 and chosen==NONE and heard.has(&"take_start") and not heard.has(&"take_one"):
		var approach:=eta
		if a.mode==&"gate" and a.gate_time<eta:
			approach=a.gate_time+(Track.SPLIT-s-g.speed*a.gate_time)/g.BASE_SPEED
		if approach>=3.95 and approach<=4.9 and damage_age>1.5 and g.speed>60. and not heard.has(&"left"):
			if say(&"take_one"): jokes[&"take_one"]=true
	var narrating:=heard.has(&"take_one") and recorded==&""
	if narrating and chosen==NONE:
		stopped=stopped+dt if g.speed<1. and g.braking else 0.
		if stopped>.8 and damage_age>1.5 and say(&"take_stop"): recorded=&"take_stop"
	# Don't scold a momentary dodge. The direction call must still fit before
	# the split. After commitment only react to the route actually taken.
	var wrong:bool=(g.pilot.lateral>5. and g.pilot.velocity>0.) if plan==-1 else (g.pilot.lateral<-5. and g.pilot.velocity<0.)
	if plan!=NONE and s>=7180. and wrong and eta>1.55 and damage_age>2.:
		veering+=dt
	else: veering=0.
	# After her bluff, drifting right is what she secretly feared. Keep the bluff intact.
	if veering>=.26 and not narrating and not memory.get("bluff_fork",false):
		if plan==-1 and not heard.has(&"left") and not heard.has(&"left_short"):
			say(&"left" if eta>3.35 else &"left_short")
		elif plan==1 and not heard.has(&"right") and not heard.has(&"right_short"):
			say(&"right" if eta>3.35 else &"right_short")
	choices.plaza(self,s,dt)
	if old<Track.SPLIT and s>=Track.SPLIT:
		chosen = int(g.road.course.branch(s,g.pilot.lateral))
		committed_at = g.elapsed
		clean = damage_age>1.7
		bridge_shield = a.shields
		starting_rank = g.traffic.rank
		repairs = a.repairs
		gates = a.gates
		# Taking another branch than the one she called counts against her for the night.
		if plan!=NONE and chosen!=plan: defiance+=1
		if Audio.radio_key in [&"left",&"left_short",&"right",&"right_short"] and Audio.radio_left>0.:
			Audio.silence()
			quiet = .32
	if chosen==NONE: return
	if old<Track.JOIN and s>=Track.JOIN: merged_at=g.elapsed
	var since:float=g.elapsed-committed_at
	if since>=1.35 and since<2.45 and s>Track.SPLIT+125. and s<8740. and clean and plan!=NONE and recorded==&"" and not heard.has(&"swerve"):
		var replay:=trip.fork(self)
		var swerve:StringName=&"" if memory.get("bluff_fork",false) else choices.fork_line(self)
		if trip.play(self,replay,&"swerve"):
			if narrating: recorded=replay
		elif swerve!=&"" and not jokes.has(swerve):
			if _banter(swerve):
				heard[&"swerve"]=true
				if narrating: recorded=swerve
		elif narrating:
			var line:=&"take_middle" if chosen==0 else &"take_left"
			if chosen==1: line=&"take_right" if bridge_shield==3 and a.shields==3 else &"take_repair"
			if say(line): recorded=line
		elif memory.get("bluff_fork",false) and chosen!=0:
			once(&"ln_x_bluff_yes" if chosen==plan else &"ln_x_bluff_no")
		elif chosen==0: once((&"ln_x_fork_m3" if defiance>=3 else &"middle") if plan==-1 else &"middle_blue")
		elif chosen!=plan:
			if chosen==1 and plan==-1 and defiance>=3: once(&"ln_x_fork_r3")
			elif chosen==1: once(&"blue_full" if bridge_shield==3 and a.shields==3 else &"blue_wrong")
			elif a.shields<2: once(&"gold_wrong")
		elif heard.has(&"left") or heard.has(&"left_short"): once(&"changed")
		elif heard.has(&"right") or heard.has(&"right_short"): once(&"changed_r")
	if surplus_at>=0. and clean and s<Track.JOIN+90. and g.elapsed-surplus_at>=.95 and damage_age>2.:
		if Audio.radio_key in [&"blue_full",&"take_right"] and not (starting_rank>1 and g.traffic.rank==1):
			_banter(&"fuel_rethink")
	if chosen==0 and starting_rank==1 and g.traffic.rank>1: lost_lead=true
	if merged_at>=0. and g.elapsed-merged_at>=.72 and s<9770. and clean and plan!=NONE and not heard.has(&"result"):
		var id:StringName = &""
		if parts: id = &"parts"
		elif chosen!=plan and starting_rank>1 and g.traffic.rank==1 and leading>.5: id = &"report_first"
		elif chosen==0 and (heard.has(&"middle") or recorded==&"take_middle"):
			if lost_lead and g.traffic.rank>1: id = &"middle_lost"
			elif g.traffic.rank<starting_rank: id = &"middle_pass"
			elif g.traffic.rank==starting_rank and recorded==&"": id = &"middle_ok"
		elif chosen==1 and a.repairs>repairs and a.shields>bridge_shield and chosen==plan: id = &"repair_ok"
		elif chosen==-1 and a.gates>=gates+3 and chosen==plan: id = &"gold_ok"
		if id!=&"" and say(id): heard[&"result"] = true

func _rival_call(leading_id:StringName, chasing_id:StringName, clear_until:float) -> void:
	var event=g.events.active
	if event and event.end()>g.distance and _needs_intro(event): return
	# The featured driver can break in only during a clear stretch.
	if Audio.showcase or g.story.preview>0. or g.speed<42. or damage_age<1.4: return
	if jokes.has(leading_id) or g.pilot.air>0. or g.arcade.shields==0: return
	var driver:int=Track.Book.CHALLENGERS[chapter]
	var rival=g.traffic.rivals[driver]
	if not rival.active or not rival.live or rival.recovery>0. or rival.finish_time!=INF or absf(rival.s-g.distance)<4.: return
	# A pass already in progress can reverse the boast before the pilot
	# finishes the first word.
	var delta:float=rival.s-g.distance
	if (delta>0. and g.traffic.rank==1) or (delta<0. and g.traffic.rank==6): return
	var rate:float=rival.pace/g.road.course.metric(rival.s,rival.x)-pace()
	if signf(delta)*(delta+rate)<4.: return
	var base:=String(leading_id if rival.s>g.distance else chasing_id)
	var last:String=g.profile.outer_takes.get(base,"")
	var alt:bool=outer.rival_alt if last.is_empty() else last==base
	var id:=StringName(base+"_alt" if alt else base)
	if not Audio.sounds.has(id): return
	var length:float=Audio.sounds[id].get_length()
	if clear_until-g.distance<(length+.7)*g.arcade.FLOW_SPEED: return
	if say(id):
		g.profile.outer_takes[base]=String(id)
		jokes[leading_id]=true
		priority=0

# A second deliberate stop during the retake. The last line is only
# possible if the driver waited to hear "off" and actually pulled away.
func _retake_stop(dt:float) -> void:
	if memory.get("take",&"")!=&"take_stop" or not heard.has(&"take_two") or g.demo: return
	if g.distance>g.road.HIGH+120. or damage_age<2. or g.arcade.shields==0: return
	if g.braking and g.speed<1. and committed_at<0.:
		if Audio.radio_left<=0.: stopped+=dt
		if Audio.radio_key==&"take_two" and stopped>.85 and _banter(&"take_brake"): stopped=0.
		elif Audio.radio_key==&"take_brake" and stopped>1.65: _banter(&"take_mute")
		elif Audio.radio_key==&"take_mute" and Audio.radio_left<.7: rolling_at=g.elapsed
		return
	stopped=0.
	if rolling_at<0. or Audio.radio_key!=&"take_mute" or not g.throttle: return
	var age:float=g.elapsed-rolling_at
	if age>=.85 and age<2.25 and g.speed>45.: _banter(&"take_caught")

func _viaduct(s:float,old:float) -> void:
	var speed:=maxf(pace(),1.)
	var eta:float=(g.road.HIGH-s)/speed
	var offered:=heard.has(&"upper_call") or heard.has(&"radio_03") or heard.has(&"retake")
	if not offered and attempts==0 and g.story.preview<=0. and s<g.road.HIGH and not Audio.showcase:
		var key:=&"upper_call" if memory.has("answered") else &"radio_03"
		if preview(g.road.HIGH-s,g.road.HIGH_PREVIEW,key):
			story_cue(3)
		return
	if offered and g.pilot.lateral>1.2 and g.pilot.lateral<7.2 and not heard.has(&"upper_bet") and not heard.has(&"upper_rails") and not heard.has(&"take_two"):
		# Time the wager against the bars themselves, not the ramp. The
		# driving part ends before the first bar, the bet before the last.
		var first:float=eta+g.road.HURDLES[0]/speed
		var last:float=eta+g.road.HURDLES[-1]/speed
		if eta>0. and first>2.65 and last>Audio.call_length(&"upper_bet")+.45: once(&"upper_bet")
		elif eta>0. and first>1.65: once(&"upper_rails")
	if heard.has(&"retake") and not heard.has(&"upper_bet") and not heard.has(&"upper_rails") and damage_age>1.5:
		if g.speed>60. and eta>=.08 and eta<=ACTION_LEAD: once(&"take_two")
	choices.hurdles(self,old)
	if old<g.road.HIGH and s>=g.road.HIGH:
		upper = g.pilot.upper
		committed_at = g.elapsed
		passed_ramp=offered and not upper and damage_age>1.5
	if committed_at>=0. and not upper and upper_exit_at<0. and offered:
		var age:float=g.elapsed-committed_at
		if age>=1.6 and age<2.5 and s>g.road.HIGH+150. and damage_age>1.:
			var line:=&"lower" if memory.get("route",NONE)==0 else &"bridge"
			if heard.has(&"take_two"): line=&"take_under"
			if not heard.has(line) and not heard.has(&"take_brake"):
				var second_miss:bool=passed_ramp and trip.last.get("high",false) and trip.changed_course()
				if not second_miss or not trip.play(self,&"lap_below",line): once(line)
	if upper and not g.pilot.upper and s<13020.:
		upper = false
		upper_exit_at = g.elapsed
	if old<13020. and s>=13020. and upper: upper_exit_at=g.elapsed
	if upper and upper_exit_at>=0. and not heard.has(&"take_brake") and hurdles==0 and damage_age>2.:
		if s>15100. and s<15700. and not heard.has(&"take_upper") and not _approaching_event(4.5):
			var reply:=trip.upper() if not heard.has(&"upper_bet") else &""
			if not trip.play(self,reply,&"take_upper") and heard.has(&"take_two"): once(&"take_upper")
	# Merely starting the recording does not establish a wager. A hit,
	# another warning, or switching the radio off can end it mid-sentence.
	if Audio.radio_key==&"upper_bet" and Audio.radio_left<=0. and trip.audible() and not Audio.radio_text.is_empty():
		wager_announced=true
	if wager_announced:
		if upper and s>=13020.: wager = 1 if hurdles==0 else -1
		# A fast run leaves no room between the last hurdle and the jump.
		# Remember who owes the drink regardless, settle it on safe ground.
		if upper_exit_at>=0. and g.elapsed-upper_exit_at>=.9:
			var result:StringName=choices.settle(self)
			var special:=result!=&""
			if not special: result=&"upper_leave" if wager==0 else (&"upper_win" if wager>0 else &"upper_lose")
			var room:float=(g.road.GAPS[0]-s)/maxf(g.speed,80.)
			if room>Audio.call_length(result)+4.3 or (s>14500. and s<15600. and g.pilot.air<=0. and damage_age>1.):
				if special: _banter(result)
				else: once(result)
	for at:float in g.road.GAPS:
		if s<at and not gaps_called.has(at): _gap_call(at,s,old)
	var e=g.events.active
	if passed_ramp and e and e.kind==g.events.BRIDGE and s>e.start+245. and s<e.end():
		if g.events.works.picked==e.side and g.events.matching and damage_age>3. and g.arcade.shields>0:
			if (heard.has(&"lower") or heard.has(&"bridge") or heard.has(&"take_under")) and Audio.radio_key in [&"lift_l",&"lift_r"]:
				_banter(&"lift_second")
		elif g.events.works.picked==-e.side and damage_age>3. and g.arcade.shields>0 and not g.demo:
			if Audio.radio_key in [&"lift_l",&"lift_r"] and s>e.start+300.: _banter(&"bars_switch")
	if s>=18110. and s<18750.:
		if (memory.get("missed_drop",false) or supplies.first_load==0) and e and e.kind==g.events.DROP: return
		_rival_call(&"ling_leads",&"ling_chases",g.story.offset+Track.Book.FINISH)

func _gap_call(at:float,s:float,old:float) -> void:
	# Match the leading edge cut out of the deck, not the centre of the hole.
	var front:=at-Track.HALF_GAP
	var distance:=front-s
	if distance>800. or distance<=0.: return
	var speed:float=maxf(pace(),1.)
	var eta:=distance/speed
	if g.speed<24. or at-s>g.flight.GAP_PREVIEW+speed*ACTION_LEAD: return
	if Audio.radio_key in [&"gap_flip",&"gap_repeat"] and Audio.radio_left>0.: return
	var second:bool=at!=g.road.GAPS[0]
	var base:="gap_ok" if second else "gap"
	var warning:StringName=&""
	# Each distance can be spoken only on the tick crossing that marker.
	# Allow time to hear the cue and still make the jump at ~0.46 s to contact.
	for m:int in [800,600,400,200]:
		if front-old<=m or distance>m: continue
		if m>200 and float(m-200)/speed>=2.95: return
		var id:=StringName(base if m==800 else base+"_"+str(m))
		if eta>=Audio.sounds[id].get_length()+.75: warning=id
		break
	if warning==&"":
		if eta>ACTION_LEAD or eta<1.05: return
		warning=&"gap_short"
	if failure_kind==&"gap" and absf(failure-at)<60. and eta>3.25: warning=&"retry_gap"
	if Audio.radio_left>.0 and eta>ACTION_LEAD: return
	if say(warning,true):
		gaps_called[at]=true
		gap_front=front
		print("GAP front=",front," distance=",snappedf(distance,.1)," eta=",snappedf(eta,.01)," speed=",snappedf(speed,.1))

func _tunnel(s:float,old:float) -> void:
	_countdown(s)
	_echo_count(s)
	_pulse_landing(s)
	if s>24000. and s<24900. and g.arcade.hits>0 and g.arcade.damage_source==&"laser" and not heard.has(&"laser_help"):
		once(&"tunnel_fast" if g.arcade.mode==&"manual" else &"tunnel")
	if old<25200. and s>=25200.: tunnel_hits = g.arcade.hits

func _countdown(s:float) -> void:
	# Only count a fresh throttle request. Pads and blue currents also
	# accelerate the ship, sometimes while the pilot is already holding X.
	var a=g.arcade
	if not counting:
		if s<22560. or s>23600. or attempts>0 or heard.has(&"count_in"): return
		# OMEN seeds replace the dark grid. Count in after either.
		if not (heard.has(&"black_grid") or heard.has(&"omen_center")) or g.events.works.fade>.05 or damage_age<1.6: return
		if g.speed<70. or a.shields<2 or a.energy<8. or a.mode==&"manual" or a.flow_left>0.: return
		if not g.demo and Input.is_action_pressed("thrust"): return
		if say(&"count_in"): counting=true
		return
	if s>25400. or g.speed<35. or damage_age<1. or a.shields<1:
		counting=false
		return
	if boost_at<0. and a.mode==&"manual":
		if heard.has(&"count_four") and (g.elapsed>count_until or g.elapsed<count_until-1.4):
			counting=false
			return
		if Audio.radio_key==&"count_in" and Audio.radio_left>.9:
			# The instruction ends at 1.50 s and "one" starts at 2.30 s.
			# Stop in the breath so she never actually says the number.
			if Audio.radio_left<1.54 and not g.demo and not jokes.has(&"count_before"):
				jump_start=true
				Audio.silence()
				quiet=.32
				choices.later(self,&"count_before",.82)
			counting=false
			return
		boost_at=g.elapsed
		jump_start=not heard.has(&"count_go")
	if boost_at>=0.:
		if g.elapsed-boost_at<.72: return
		if heard.has(&"count_four"):
			if Audio.radio_key!=&"count_four" or g.elapsed-boost_at>1.7 or _banter(&"count_beat"): counting=false
		elif not jump_start and echo_presses>=2: counting=false
		elif jump_start:
			var recalled:bool=trip.last.get("waited",false) and trip.play(self,&"lap_early",&"count_jump")
			counting=not recalled and not say(&"count_jump")
		elif trip.last.get("waited")==false and trip.play(self,&"lap_wait",&"count_good"):
			counting=false
		elif memory.get("unanswered",false) and not jokes.has(&"count_heard"):
			counting=not _banter(&"count_heard")
		else: counting=not say(&"count_good")
	elif count_until>=0. and g.elapsed>=count_until:
		if heard.has(&"count_four") or g.demo or a.energy<8. or not g.throttle or a.flow_left>0.:
			counting=false
		elif Audio.radio_key!=&"count_go" or _approaching_event(5.,g.arcade.FLOW_SPEED):
			counting=false
		elif _banter(&"count_four"): count_until=g.elapsed+1.7
		else: counting=false
	elif count_until>=0.: return
	elif not heard.has(&"count_two"): once(&"count_two")
	elif once(&"count_go"): count_until=g.elapsed+Audio.radio_left+1.85

# Three short taps with a rest after the third. Gates don't count.
func _short_answer(s:float) -> void:
	if Audio.showcase or attempts>0 or g.story.preview>0.: return
	if heard.has(&"bean_list") and Audio.radio_key==&"bean_list":
		if chapter==0 and not g.throttle and parked.stunts.cut_intro(self): return
		if chapter==0 and s>g.story.start_station()+1.:
			if bean_reply_at<0.:
				# Let the joke breathe, then answer the actual departure.
				var at:float=Audio.sounds[&"bean_list"].get_length()-Audio.radio_left
				bean_reply_at=g.elapsed+.4
				for breath:float in [.62,1.94,2.55,3.14,3.72,4.24,4.79,5.41,6.12,6.96,8.04,9.88]:
					if breath-at>=.34:
						bean_reply_at=g.elapsed+breath-at
						break
			if g.elapsed>=bean_reply_at: say(&"bean_moved",true)
		elif chapter==2 and _approaching_event(4.5):
			Audio.silence()
			quiet=0.
		else:
			say(&"bean_still" if chapter==0 else &"bean_three")
		return
	if jokes.has(&"bean_list") or Audio.radio_left>0. or quiet>0.: return
	if chapter==0:
		if g.demo or g.departed or g.elapsed<3.8 or not heard.has(&"check_in") or games.phase!=games.CLOSED: return
		if parked.stunts.opening() or heard.has(&"idle_pedals") or (g.braking and Input.is_action_pressed("gas")): return
	else:
		if Audio.radio_key!=&"count_jump" or not heard.has(&"count_two"): return
		if damage_age<3. or g.arcade.shields<2 or g.speed<70.: return
		if not Audio.sounds.has(&"bean_list") or not Audio.sounds.has(&"bean_three"): return
		var span:float=Audio.sounds[&"bean_list"].get_length()+Audio.sounds[&"bean_three"].get_length()
		if _approaching_event(span+4.2,g.arcade.FLOW_SPEED): return
	_banter(&"bean_list")

func _pulse_landing(s:float) -> void:
	if heard.has(&"bean_list") or damage_age<2. or g.arcade.shields==0: return
	if heard.has(&"bean_catch"):
		if Audio.radio_key==&"bean_catch" and s<29300. and g.pilot.air<=0. and g.pilot.rise==0.:
			_banter(&"bean_deck")
		return
	var e=g.events.active
	if not e or e.kind!=g.events.PULSE or s<e.start or s>e.start+54.: return
	var works=g.events.works
	if works.jump and works.jumped and g.pilot.air>1.5 and (heard.has(&"pulse_l") or heard.has(&"pulse_r")):
		_banter(&"bean_catch")

func _echo_count(s:float) -> void:
	if g.demo or attempts>0 or s>27100. or jokes.has(&"count_echo"): return
	if Audio.radio_key not in [&"count_go",&"count_good",&"lap_wait",&"count_heard",&"bean_three"] or not heard.has(Audio.radio_key): return
	var down:bool=g.arcade.mode==&"manual" and Input.is_action_pressed("thrust")
	var interval:float=g.elapsed-echo_edge
	if damage_age<1.5 or g.speed<50.:
		echo_presses=0
		echo_down=false
		return
	if down!=echo_down:
		if down:
			if interval>.68 or interval<.055: echo_presses=0
		elif interval>=.045 and interval<=.38:
			echo_presses+=1
		else: echo_presses=0
		echo_down=down
		echo_edge=g.elapsed
	elif not down and interval>.74 and echo_presses==3:
		if interval>2.6 or _approaching_event(7.7,g.arcade.FLOW_SPEED):
			echo_presses=0
		elif _banter(&"count_echo"): echo_presses=0

func _light_courier(side:int) -> void:
	plan=side
	g.traffic.guide_side=side
	g.vistas.river.guide_side=side

func _book_bridge(s:float) -> void:
	# Both outer decks are open. Only bluff about which courier is waiting.
	# Never substitute a bluff for a safety call or an outstanding wager.
	if memory.get("ignored",0)<2 or memory.get("bet",0)!=0 or attempts>0: return
	if s<34550. or s>35780. or g.speed<60. or damage_age<1.6 or g.arcade.shields<2: return
	if heard.has(&"book_l") or heard.has(&"book_r"): return
	if not (heard.has(&"cargo_ship") or heard.has(&"relay_mid") or heard.has(&"mirror_twin")): return
	if (37200.-s)/g.speed<4.3: return
	say(&"book_l" if memory.get("route",0)==1 else &"book_r")

# Brake and wait before choosing a bridge to get her to correct the call.
func _wait_for_truth(dt:float) -> void:
	if g.demo or bluff==NONE or chosen!=NONE or g.distance>=Track.Skyway.FORK: return
	if not g.braking or g.speed>=1. or damage_age<2. or g.arcade.shields<2:
		stopped=0.
		return
	if Audio.radio_left>0.: return
	stopped+=dt
	if not heard.has(&"corrected") and stopped>=1.65:
		if _banter(&"bluff_wait_l" if plan<0 else &"bluff_wait_r"):
			heard[&"corrected"]=true
			stopped=0.
	elif heard.has(&"corrected") and stopped>=3.2:
		_banter(&"bluff_sorry")

func _switch_bridge(s:float) -> void:
	# She needs a moment to see what actually happened. The new light and
	# the usable slipstream move together, even if a collision cut the joke.
	if committed_at<0. or g.elapsed-committed_at<1.05: return
	if plan!=chosen: _light_courier(chosen)
	if s>39300. or damage_age<1.5 or heard.has(&"outed"): return
	var line:StringName
	if heard.has(&"corrected"):
		if chosen==bluff: line=&"truth_wrong"
		elif chosen!=0: line=&"truth_right"
		else: line=&"bluff_straight" if heard.has(&"bluff_sorry") else &"truth_middle"
	elif chosen==bluff: line=&"cover_l" if chosen<0 else &"cover_r"
	elif chosen!=0: line=&"got_l" if chosen<0 else &"got_r"
	else: line=&"third_way" if memory.get("route",NONE)==0 else &"third_open"
	# Include the longer outer arc and leave a breath before the results.
	var remaining:float=g.story.offset+Track.Book.FINISH-s
	if chosen!=0:
		var lane=g.road.course.skyway.lane(chosen)
		remaining+=lane.distance[-1]-lane.distance[roundi(Track.Skyway.index(s))]-(Track.Skyway.JOIN-s)
	if remaining/maxf(100.,g.speed)+.33<Audio.sounds[line].get_length(): return
	var corrected:bool=heard.has(&"corrected") and line!=&"bluff_straight"
	if (_banter(line) if corrected else say(line)): heard[&"outed"]=true

# "Don't let me win" only counts when the pilot really brakes with Yan
# behind, holds for her to pass and leaves her clear of the nose.
func _watch_yan(dt:float) -> void:
	if g.demo or let_yan_by or not (heard.has(&"yan_chases") or heard.has(&"yan_chases_alt")) or g.distance>=33300.: return
	var yan=g.traffic.rivals[Track.Book.CHALLENGERS[3]]
	if not g.braking or damage_age<3. or yan.recovery>0. or not yan.live or g.pilot.slide>0.:
		yield_time=0.
		return
	var delta:float=yan.s-g.distance
	if yield_time==0. and (delta> -9. or Audio.radio_key not in [&"yan_chases",&"yan_chases_alt"] or Audio.radio_left>1.1): return
	yield_time+=dt
	if delta>9. and yield_time>=.65 and g.speed<56.: let_yan_by=true

func _river(s:float,old:float) -> void:
	if s<32200. and (heard.has(&"laser_clean") or heard.has(&"laser_rough")): once(&"radio_05")
	if s>=31550. and s<32700. and heard.has(&"radio_05"):
		# Save the approach for the freighter or merging traffic, even
		# when the current delayed Yan's first opportunity to call.
		_rival_call(&"yan_leads",&"yan_chases",33000.)
	if s<34000. and g.pilot.slide>0. and not heard.has(&"radio_05"): _aside(&"water")
	_book_bridge(s)
	if s>34100. and s<=34600. and not heard.has(&"radio_05") and memory.get("bet",0)==0:
		once(&"river_quiet")
	var eta:float = (Track.Skyway.FORK-s)/maxf(80.,g.speed)
	if plan==NONE and s>=37200. and eta<=8.5 and eta>3.9:
		var route:int = memory.get("route",0) if g.arcade.shields>1 else 0
		var id:=&"guide_mid" if memory.get("route",NONE)==0 else &"guide_safe"
		if route!=0: id = &"guide_left" if route==-1 else &"guide_right"
		if g.arcade.shields>1 and damage_age>1.5 and (heard.has(&"book_l") or heard.has(&"book_r")):
			route=-1 if heard.has(&"book_l") else 1
			id=&"bluff_r" if route<0 else &"bluff_l"
		# He has gone against her all night, so she stops calling the side and follows his line.
		if (not g.demo and g.profile.settings.difficulty>0) or (defiance>=5 and g.arcade.shields>1): id=&"your_call"
		if say(id):
			_light_courier(route)
			if id in [&"bluff_l",&"bluff_r"]: bluff=-route
	if heard.has(&"your_call") and s>=Track.Skyway.OPEN and old<Track.Skyway.FORK:
		var x:float=g.pilot.lateral
		# Hysteresis before the split, then use the exact road the hull entered.
		var edge:float=Track.HALF+(.8 if plan==0 else -.8)
		if s>=Track.Skyway.FORK: edge=Track.HALF
		var side:=int(signf(x)) if absf(x)>edge else 0
		choices.escort(self,side)
		if plan!=side: _light_courier(side)
	if old<Track.Skyway.FORK and s>=Track.Skyway.FORK and damage_age>1.5:
		chosen = int(g.road.course.branch(s,g.pilot.lateral))
		committed_at = g.elapsed
		if plan!=NONE and chosen!=plan and not heard.has(&"your_call") and bluff==NONE: defiance+=1
	if bluff!=NONE:
		_switch_bridge(s)
		return
	if s>39300. or chosen==NONE or plan==NONE or damage_age<1.5: return
	if g.elapsed-committed_at<1.15: return
	if heard.has(&"trust_roll") or heard.has(&"trust_middle") or heard.has(&"trust_swap") or heard.has(&"lap_swap") or heard.has(&"lap_straight"): return
	if not heard.has(&"your_call") and trip.play(self,trip.river(self)): return
	if memory.get("followed",false) and plan!=0 and g.arcade.shields>=2 and attempts==0 and not heard.has(&"guide_miss") and not heard.has(&"guide_swap"):
		var line:=&"trust_middle" if chosen==0 else (&"trust_roll" if chosen==plan else &"trust_swap")
		# "头一回没听我的" is only true when this fork is the first time he went against her.
		if line==&"trust_middle" and defiance>1: line=&""
		if line!=&"" and chosen!=plan or (s>=Track.Skyway.INVERT and g.traffic.following_guide and not heard.has(&"guide_follow")):
			if _banter(line): return
	if heard.has(&"your_call"):
		if choices.swapped:
			_banter(&"escort_twist" if chosen==0 else &"escort_side")
		elif chosen!=0: once(&"roll_left" if chosen<0 else &"roll_right")
		elif memory.get("route",NONE)==0 and g.speed>30.: once(&"bet_middle")
	elif chosen==plan:
		if s<Track.Skyway.INVERT: return
		if chosen!=0: once(&"guide_follow")
		elif g.traffic.rank>1 and absf(g.pilot.lateral)>=2.8 and g.arcade.energy<80. and not g.traffic.following_guide: once(&"guide_calm")
	elif chosen==0: once(&"guide_miss")
	else: once(&"guide_rebel" if heard.has(&"guide_mid") else &"guide_swap")

# Two missed shots after charging: coach exactly the next opportunity.
# Arm and fire come from the actual gate and the live weapon state.
func _spotter() -> void:
	var fight=g.eclipse
	if shot_held and not Input.is_action_pressed("thrust"): shot_held=false
	if fight.finish or fight.death>=0. or fight.change>0.: return
	if early_hit>0. and g.elapsed>=early_hit:
		if g.elapsed-early_hit<.6 and fight.raid<0. and damage_age>1.:
			_banter(&"shot_early")
		early_hit=-1.
	if shot_wave<0 or fight.wave>shot_wave: return
	if shot_prompt!=&"":
		# A fly-by can start on the exact frame that charge expires.
		if fight.raid>=0. and (fight.raid<3.3 or damage_age<1.): return
		if fight.raid<0. and (fight.wave!=shot_wave or fight.beat>1.45): return
		if _banter(shot_prompt):
			jokes[&"spotter"]=true
			heard[last_miss]=true
			shot_prompt=&""
		return
	if fight.wave!=shot_wave or not fight.armed or fight.fired or heard.has(&"shot_now"): return
	if g.arcade.mode==&"manual" or not g.throttle or damage_age<.45: return
	# Only call the shot once he is back on the centre line, where it can land.
	if absf(g.pilot.lateral)>=2.85: return
	if fight.period-fight.beat>=1.42 and fight.beat-fight.ring_time>=.13:
		_banter(&"shot_now")

func _brief_direction() -> void:
	var fight=g.eclipse
	if brief_wave<0 or fight.wave!=brief_wave or fight.finish or fight.death>=0.: return
	if fight.raid>=0. or fight.change>0.: return
	if memory.get("bluffed",false) and not memory.get("corrected",false): return
	if not heard.has(&"bean_brief"):
		if fight.beat<.25 or fight.beat>1.45 or damage_age<2. or g.arcade.shields==0: return
		if last_miss==&"miss_ring": _banter(&"bean_brief")
		return
	if Audio.radio_key!=&"bean_brief" or fight.beat<fight.CONTACT+.27 or fight.ring_time-fight.beat<1.65: return
	var dx:float=fight.gate_x-g.pilot.lateral
	var cue:=&"bean_hold" if absf(dx)<=2.72 else (&"bean_left" if dx<0. else &"bean_right")
	if _banter(cue): brief_wave=-1

func _blue_ring(dt:float) -> void:
	if not memory.get("bluffed",false) or memory.get("corrected",false) or attempts>0: return
	var fight=g.eclipse
	if fight.finish or fight.death>=0. or fight.phase!=1: return
	if ring_reply!=&"":
		ring_delay-=dt
		if ring_delay>0. or damage_age<=1.: return
		if fight.raid>=0. or fight.change>0.: return
		if say(ring_reply): ring_reply=&""
		return
	# Once the beams have landed, aim points at the real ring. Wait for a
	# lateral target with time to hear the whole direction before crossing.
	if ring_wave>=0 or fight.raid>=0. or fight.change>0. or damage_age<1. or fight.wave==shot_wave: return
	if fight.beat<fight.CONTACT+.2 or fight.ring_time-fight.beat<2.6 or absf(fight.gate_x)<3.: return
	if say(&"real_l" if fight.gate_x<0. else &"real_r"): ring_wave=fight.wave

# Reuse the opening radio check. Only a fresh press after the invitation
# counts. Leave the sunrise, the recording and normal skip controls alone.
func answer_radio(event:InputEvent) -> bool:
	if g.demo or not heard.has(&"passenger") or not event.is_action("thrust"): return false
	var answered:=heard.has(&"ln_x_yes") or heard.has(&"ln_x_yes_loud")
	if not answered and g.eclipse.death<g.eclipse.ASK_UNTIL:
		if seat_press<0. and event.is_action_pressed("thrust"):
			seat_press=g.eclipse.death
			Audio.play_once(&"boost_start",-9.)
		return true
	return false

func private_channel(t:float) -> void:
	if Audio.radio_left>0.: return
	if jokes.has(&"open_yes") and not jokes.has(&"open_dawn") and t>=g.eclipse.ROLL+39. and t<g.eclipse.END-3.:
		if say(&"open_dawn",true): jokes[&"open_dawn"]=true
		return
	if seat_press>=0. and t-seat_press>=.77 and t<g.eclipse.DAWN-2.1:
		# A held boost is a loud yes to her question about the broken mic.
		var id:=&"ln_x_yes_loud" if Input.is_action_pressed("thrust") else &"ln_x_yes"
		if say(id,true): seat_press=-1.

func decide_tape(t:float,dt:float) -> void:
	# A gesture on the open sea, never the steering carried through combat.
	if not tape_choice(): return
	if t<15.1 or t>=g.eclipse.FILM: return
	if not heard.has(&"tape_ask"):
		if t<16. and Audio.radio_left<=0.: say(&"tape_ask",true)
		return
	if heard.has(&"tape_done"): return
	if t<20.8:
		var axis:float=g.eclipse.steer() if g.demo else Input.get_axis("left_bank","right_bank")
		if absf(axis)<.3: tape_ready=true
		if not tape_ready or t<16.3: return
		if absf(axis)<.45 or tape_hold*axis<0.: tape_hold=0.
		if absf(axis)>=.45: tape_hold+=signf(axis)*dt
		var side:=int(signf(axis))
		# Require a longer countersteer to change an existing choice.
		if side!=tape_side and absf(tape_hold)>=(.12 if tape_side==0 else .32):
			if tape_side!=0: choices.tape_changes+=1
			tape_side=side
		return
	if t<20.9 or Audio.radio_left>0.: return
	if say(choices.tape_line(tape_side),true):
		heard[&"tape_done"]=true
		if tape_side<0: heard[&"tape_save"]=true

func tape_choice() -> bool:
	return memory.get("bluffed",false) and memory.get("take",&"")!=&""

func play_tape() -> void:
	# Only a deliberate left turn shares the tape over the credits. If the
	# driver stays silent, Lan keeps her own copy off the air.
	if tape_side!=-1 or not heard.has(&"tape_save") or Audio.radio_left>0.: return
	var id:StringName=&"outtake" if memory.get("under",false) else memory.get("take",&"")
	if id!=&"" and not heard.has(id): say(id,true,true)
