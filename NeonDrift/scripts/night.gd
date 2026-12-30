extends Node3D
## Eight last sectors and two playable breaks in the armour fight. Nothing
## here runs in endless mode. All times are race time, including photo cues.
const Route=preload("res://scripts/night_route.gd")
const Track=preload("res://scripts/track.gd")
const GOAL:=["引爆烟花","跟随云鲸","接通电极","锁定磁拖","击碎音墙","超越残影","追上电流","接力加速","回收碎甲","反射炮火"]
const WIN:=["烟花升空","乘上气流","电极接通","磁拖接合","音墙破碎","超越残影","引雷成功","尾流接力","碎甲回收","反射命中"]
const HINT:=["压过金色引信","沿云鲸的光带飞行","穿过带电触点","跟住牵引艇下的光带","音墙变白时点按%s","记住这 3 公里的用时","沿水下电流行驶","跟住前车的尾流","接住下落的金色碎甲","炮圈变白时点按%s"]
const SFX:=[&"bloom", &"whale", &"coil", &"magnet", &"glass", &"mirror", &"surge", &"relay", &"magnet", &"reflect"]
# End station, lane centre, length of the line to hold. Combat uses a time
# and an incoming lane in lieu of a fixed station in the world.
const BEATS:=[
	[Vector3(860,-5,0),Vector3(2040,5,0),Vector3(3270,0,0),Vector3(4560,-6,0),Vector3(5870,6,0),Vector3(7100,-3,0),Vector3(8100,4,0)],
	[Vector3(2040,4,640),Vector3(3350,-4,670),Vector3(4800,4,630),Vector3(6410,-3,810),Vector3(8040,3,725)],
	[Vector3(920,5,0),Vector3(2120,-5,0),Vector3(3070,4,0),Vector3(3930,-3,0),Vector3(4850,3,0),Vector3(6350,-6,0),Vector3(7670,5,0)],
	[Vector3(1500,3,540),Vector3(2670,-6,660),Vector3(3680,5,620),Vector3(4830,-4,720),Vector3(6820,4,590),Vector3(8050,-3,540)],
	[Vector3(1150,0,0),Vector3(2330,0,0),Vector3(3790,0,0),Vector3(5280,0,0),Vector3(6410,0,0),Vector3(8010,0,0)],
	[],
	[Vector3(1350,-5,510),Vector3(2510,4,660),Vector3(3890,-3,720),Vector3(5160,5,760),Vector3(6560,-4,690),Vector3(8000,4,650)],
	[Vector3(1660,-5,760),Vector3(3070,4,820),Vector3(4510,-4,820),Vector3(6010,3,820),Vector3(7550,-3,850)],
	[Vector3(4.1,-5,0),Vector3(8.6,6,0),Vector3(12.2,-2,0),Vector3(16.6,-7,0),Vector3(21.4,6,0)],
	[Vector3(3.9,0,0),Vector3(8.1,0,0),Vector3(12.35,0,0),Vector3(16.75,0,0),Vector3(21.75,0,0)]]
const RADIUS:=3.25
const HOLD:=.54
const FLASH:=1.2
var g
var art:=preload("res://scripts/night_art.gd").new()
var race:=-1
var mode:=-1
var origin:=0.
var u:=-INF
var cursor:=0
var hits:=0
var phase_hits:=0
var gained:=0
var won:=false
var pulse:=0.
var hit_id:=-1
var flash:=0.
var muffle:=0.
var hint:=""
var caption:=""
var guided:=0.
var missed:=false
var result:=""
var strike:=-INF
var lit:=false
var tap_left:=0.
var wall_tapped:=false
var nose_reach:=0.
var echo:=preload("res://scripts/prism_echo.gd").new()
var album:=preload("res://scripts/night_album.gd").new()
var voice:=preload("res://scripts/night_radio.gd").new()
var progress:=0.
var feats:=0
var entrance:=false
var previous_x:=0.
var special:=false
# Seconds of input against the current mark, and a press before the white flash.
var away:=0.
var early:=false

func setup(root) -> void:
	g=root
	nose_reach=-g.pilot.shell.get_node("Monocoque").get_aabb().position.z
	name="Night"
	add_child(art)
	art.setup(self)

func reset() -> void:
	race=(8 if g.boss() else g.road.course.stage()) if g.story.active else -1
	origin=g.story.offset+Route.START
	u=g.distance-origin if race in range(8) else -INF
	mode=race
	_reset_targets()
	gained=0
	hits=0
	feats=0
	won=false
	flash=0.
	pulse=0.
	hit_id=-1
	strike=-INF
	result=""
	entrance=false
	voice.reset(mode)
	muffle=0.
	Audio.veil=0.
	previous_x=0.
	echo.reset()
	album.reset(race)
	if race==8 and not g.demo and g.check_id.is_empty():
		g.story.stars|=album.earned_stars()
		if g.ui.gallery.playing:g.story.stars|=g.ui.gallery.trial_stars
	art.reset()

func _reset_targets() -> void:
	cursor=0
	phase_hits=0
	guided=0.
	progress=0.
	missed=false
	lit=false
	tap_left=0.
	wall_tapped=false
	hint=""
	caption=""
	special=false
	away=0.
	early=false

func begin_salvage(phase:int) -> void:
	_reset_targets()
	mode=7+phase
	voice.reset(mode)
	special=true
	entrance=true
	u=0.
	if phase==2: g.arcade.energy=100.
	_sound(&"relay",-4.)

func active() -> bool:
	return race>=0 and (special if race==8 else u>=0.)

func target_count() -> int:
	return 1 if race==5 else (10 if race==8 else BEATS[race].size())

func _sound(id:StringName,db:float) -> void:
	Audio.play_once(id,db)

func _label() -> String:
	return ("碎甲回收" if mode==8 else Route.TITLES[race])

func timed() -> bool:
	return mode==4 or mode==9

func tap(ignited:bool) -> void:
	if not active() or not timed(): return
	if mode==4:
		# Sample the visible cue before this burst changes the approach speed.
		if ignited: wall_tapped=lit
		if not lit and progress>0.: early=true
	else:
		tap_left=.12

func _tip() -> String:
	if mode==5 and u>=Route.ECHO_MID: return "再跑一次   ·   超越刚才的自己"
	if mode==7 and cursor<5: return "跟住"+g.Book.DRIVERS[cursor]+"的尾流"
	if timed():
		if g.controls.touch: return HINT[mode].replace("点按%s","油门上滑")
		return HINT[mode]%g.controls.hint("X","空格")
	return HINT[mode]

func line(mark:Vector3,t:float,i:int) -> float:
	if mark.z<=0.: return mark.y
	var k:=clampf((t-mark.x)/mark.z+1.,0.,1.)
	var sign_x:=1. if i%2==0 else -1.
	if mode==6: return mark.y+sign_x*3.45*sin(k*TAU-.7)
	if mode==3: return mark.y+sign_x*lerpf(-3.4,3.4,smoothstep(.12,.93,k))
	return mark.y+sign_x*2.45*sin(PI*k-.7)

# The same five racers keep their stations, collisions and finish clocks.
# Change their target speed and lane, never their position, for the handoff.
func relay_drive(e,normal:Vector2) -> Vector2:
	var i:int=e.grid
	var mark:Vector3=BEATS[7][i]
	var k:=u-mark.x+mark.z
	var gap:float=e.s-origin-u
	var side:=signf(mark.y)
	var slot:float=[-2.,2.,-1.,1.,0.][i]
	var target:float
	var lane:float
	if u>=5900. and (feats & (1<<i))!=0:
		# Successful escorts regroup on the deck, then race the final straight.
		var join:=smoothstep(7170.,7950.,u)
		lane=lerpf(side*(10.+absf(slot)),slot*4.85,join)
		target=lerpf(90.+i*21.,28.-absf(slot)*8.,join)
	elif cursor==i and k>=-1850.:
		var enter:=smoothstep(-590.,-120.,k)
		lane=lerpf(side*9.6,line(mark,e.s-origin,i),enter*smoothstep(5.,10.,gap))
		var aligned:=1.-smoothstep(1.,RADIUS+1.,absf(g.pilot.lateral-line(mark,u,i)))
		var close:=smoothstep(0.,mark.z*.4,k)*aligned
		var pull:=smoothstep(135.,225.,g.speed)
		target=lerpf(68.,15.-4.*close-2.*pull,enter)
		if not g.throttle: target+=13.
	elif k<0. and k>=-3200.:
		lane=side*10.
		target=115.+i*12.
	elif cursor>i and u<mark.x+490.:
		lane=side*10.
		target=105.
	else:
		# A late start or a stop must not send a future leader past its turn.
		if k<0. and gap>260.: normal.x=minf(normal.x,g.speed)
		# Leave the active slipstream clear for the player.
		if cursor<5 and gap> -32. and gap<100.:
			var next:Vector3=BEATS[7][cursor]
			if next.x-next.z-u<530.:
				var path:=line(next,e.s-origin,cursor)
				if absf(normal.y-path)<4.7: normal.y=path+(5.2 if e.x>path else -5.2)
		return normal
	# Close from the side, with a wider gap while the driver waits for us.
	var error:=target-gap
	var correction:=clampf(error*1.8,-maxf(35.,g.speed*.5),maxf(64.,g.speed*.55))
	var catchup:=lerpf(26.,145.,smoothstep(38.,260.,-gap))
	var pace:=clampf(g.speed+correction,0.,maxf(345.,g.speed+catchup))
	return Vector2(pace,lane)

func relay_in_range(i:int) -> bool:
	var car=g.traffic.rivals[i]
	var gap:float=car.s-g.distance
	if not car.active or not car.live or gap<=6. or gap>=g.traffic.WAKE_RANGE: return false
	return absf(car.x-g.pilot.lateral)<RADIUS and absf(car.x-line(BEATS[7][i],car.s-origin,i))<RADIUS

func relay_lead() -> int:
	# Keep the outgoing car's wake for its first half-second of pulling away.
	return hit_id if hit_id>=0 and pulse>.71 else cursor

func auto_boost() -> bool:
	if u<0. or race==8: return false
	if race==5: return (u>=Route.ECHO_MID or u<Route.ECHO_IN-530.) and g.arcade.energy>0.
	if mode==4: return false
	return g.arcade.energy>24. or (u>=7350. and g.arcade.energy>0.)

func steer() -> float:
	var x:=0.
	if mode>=0 and cursor<BEATS[mode].size():
		var mark:Vector3=BEATS[mode][cursor]
		x=line(mark,u+g.speed*.21,cursor)
	elif race==5 and u>=Route.ECHO_IN and u<Route.ECHO_OUT:
		x=5.*sin((u-Route.ECHO_IN)*TAU/1500.) if u<Route.ECHO_MID else -2.6*sin((u-Route.ECHO_IN)*TAU/1500.)
	return clampf((x-g.pilot.lateral)*.56-g.pilot.velocity*.038,-1.,1.)

func _award(id:int) -> void:
	var bus=g.arcade
	voice.pending=&""
	g.tower.scene_calls.clear_beat()
	bus.event.emit(&"scene",StringName("win"+str(mode)),g.distance,g.pilot.lateral,0.)
	hits+=1
	feats|=1<<(id+(5 if mode==9 else 0))
	var points:=500+100*hits
	if mode==5: points=3000
	bus.bonus_points+=points
	gained+=points
	bus.energy=minf(100.,bus.energy+(35. if timed() or mode==5 else 21.))
	bus.charge_flash=1.
	if race==8:
		phase_hits+=1
		if hits%2==0 and bus.shields<3:
			bus.reward(&"repair",g.distance,g.pilot.lateral)
			voice.repaired=id+1
	else:
		bus.build_flow(14.,g.distance,g.pilot.lateral)
		bus.extend_burst(&"gate",1.38)
		if mode==7 or (mode==3 and id==3): bus.extend_burst(&"express",1.1)
	missed=false
	pulse=1.
	strike=u
	hit_id=id
	if mode==4: art.music.impact(g,id)
	flash=FLASH
	_sound(SFX[mode],-4. if mode!=1 else -5.)
	won=hits>=ceili(target_count()*.6)
	if race==5: won=true
	result=WIN[mode]+"   +%d"%points
	if race==7: result=g.Book.DRIVERS[id]+"   ·   "+result
	if race==8 and hits%2==0 and bus.shields>0: result+="   ·   护盾 %d"%bus.shields

# The stick pushed away from the line she asked for, or the throttle let go.
func _against(target:float,user_x:float,dt:float) -> void:
	var axis:=Input.get_axis("left_bank","right_bank")
	var off:=user_x-target
	if not g.throttle or (absf(off)>=RADIUS and absf(axis)>.3 and signf(axis)==signf(off)):
		away+=dt

func _miss() -> void:
	voice.pending=&""
	g.tower.scene_calls.clear_beat()
	var key:=StringName("lose"+str(mode))
	if timed() and not wall_tapped:
		if early: key=&"badtap"
		elif g.tower.jokes.has("play_"+String(key)): key=&"late"
	g.arcade.event.emit(&"scene",key,g.distance,g.pilot.lateral,0.)
	missed=true
	flash=1.
	result="再试下一处" if cursor+1<BEATS[mode].size() else "错过了"
	if wall_tapped: result="氮气中断"
	elif timed(): result="错过白光" if cursor+1>=BEATS[mode].size() else "等白光亮起时再点按"

func _echo(old:float,dt:float) -> void:
	var complete:bool=echo.complete
	var before:=echo.second
	echo.step(old,u,g.elapsed,dt,g.pilot)
	if old<Route.ECHO_IN and u>=Route.ECHO_IN: _sound(&"mirror",-8.)
	if before<0. and echo.second>=0.:
		g.arcade.event.emit(&"scene",&"echo",g.distance,g.pilot.lateral,0.)
		if DisplayServer.get_name()!="headless": art.music.write_trace(g.road.asphalt,echo)
		_sound(&"mirror",-4.)
		g.arcade.energy=minf(100.,g.arcade.energy+66.)
		flash=1.8
		result="残影已生成   ·   氮气补给"
	if not complete and echo.complete:
		if echo.delta>=.005: _award(0)
		else: _miss()
		voice.beat(self,echo.delta>=.005,voice.lift>1.)
		result=echo.result()
		flash=2.4
	if echo.complete: caption=echo.result()
	elif echo.second>=0.:
		caption=("领先 %.2f 秒" if echo.delta>=0. else "落后 %.2f 秒")%absf(echo.delta)
	elif echo.first>=0.: caption="记录中   %.2f 秒"%(g.elapsed-echo.first)
	else: caption="第 1 段   ·   3 km"
	if u>=Route.ECHO_IN and u<Route.ECHO_MID: progress=(u-Route.ECHO_IN)/Route.REPEAT
	elif u>=Route.ECHO_MID: progress=clampf((u-Route.ECHO_MID)/Route.REPEAT,0.,1.)
	if u<Route.ECHO_IN+510. or absf(u-Route.ECHO_MID)<450.: hint=_tip()

func _play(old:float,dt:float) -> void:
	var marks:Array=BEATS[mode]
	caption=GOAL[mode]+"   %d / %d"%[phase_hits if special else hits,marks.size()]
	if won and not special: caption+="   ★"
	lit=false
	if cursor>=marks.size(): return
	var mark:Vector3=marks[cursor]
	var left:=mark.x-u
	var reached:=left<=(nose_reach if mode==4 else 0.)
	if mode==7 and left-mark.z<=355.: caption=g.Book.DRIVERS[cursor]+"领航   ·   "+caption
	var user_x:float=g.pilot.lateral
	var success:=false
	if u<(3.1 if special else 615.) or left-mark.z<(2.5 if special else 410.):
		hint=_tip()
	if timed():
		var seconds:=left if special else left/maxf(110.,g.speed)
		var ahead:=1.15 if special else .88
		lit=seconds<=ahead and seconds>=-.035
		if seconds<2.3:
			var key: String = g.controls.hint("X","空格")
			hint=("现在点按 "+key+"   ·   "+GOAL[mode]) if lit else _tip()
			if lit and not g.throttle: hint="保持油门   ·   点按 "+key
			if lit and g.controls.touch: hint="油门上滑   ·   "+GOAL[mode]
			progress=clampf(1.-seconds/2.3,0.,1.)
		if seconds<1.52 and g.arcade.energy<34.: g.arcade.energy=34.
		if tap_left>0. and not lit and seconds>ahead and seconds<2.3:
			early=true
			tap_left=0.
		if mode==4:
			if g.demo and lit and not wall_tapped and seconds<=ahead*.66:
				tap(g.arcade.tap_nitro())
			# The wall spans the track. Resolve once, on the tick the nose crosses it.
			success=reached and wall_tapped and g.throttle and g.arcade.mode==&"manual"
		elif lit and ((g.demo and seconds<=ahead*.66) or tap_left>0.) and g.throttle:
			if g.demo: g.arcade.tap_nitro()
			tap_left=0.
			success=true
	elif mark.z>0.:
		if left<=mark.z and left>=-12.:
			_against(line(mark,u,cursor),user_x,dt)
			if absf(user_x-line(mark,u,cursor))<RADIUS and g.throttle and (mode!=7 or relay_in_range(cursor)):
				guided+=maxf(0.,minf(u,mark.x)-maxf(old,mark.x-mark.z))
				g.arcade.energy=minf(100.,g.arcade.energy+dt*3.5)
			progress=clampf(guided/(mark.z*HOLD),0.,1.)
			success=progress>=.999
			if not success: hint=GOAL[mode]+"    %d%%"%roundi(progress*100.)
	elif left<=0.:
		var x:=lerpf(previous_x,user_x,clampf((mark.x-old)/maxf(.00001,u-old),0.,1.))
		success=absf(x-mark.y)<=RADIUS and g.throttle
	elif left<maxf(g.speed,110.)*1.4:
		_against(mark.y,user_x,dt)
	if success or reached:
		if success: _award(cursor)
		else: _miss()
		if mode!=8: voice.beat(self,success,(timed() and not wall_tapped) or away>=.35,("e" if early else "l") if timed() else "")
		away=0.
		early=false
		wall_tapped=false
		cursor+=1
		guided=0.
		progress=0.
		lit=false

func step(old:float,dt:float) -> void:
	if race<0 or g.arcade.destroyed: return
	pulse=move_toward(pulse,0.,dt*.58)
	flash=maxf(0.,flash-dt)
	hint=""
	muffle=0.
	var previous:=old-origin
	if race==8:
		if g.eclipse.salvage<0.:
			u=-INF
			special=false
			return
		previous=u
		u=g.eclipse.salvage
	else: u=g.distance-origin
	if u<0.: return
	if not entrance:
		entrance=true
		_sound(&"nightfall",-6.)
	if race==5: _echo(previous,dt)
	else: _play(previous,dt)
	if race==4:
		var silence:float=(1.-pulse)*(1.-hits/6.)*Track.window(u,0.,370.,8010.,8480.)
		muffle=silence*.99
		Audio.veil=silence
	if race==6:
		muffle=.85*Track.window(u,1000.,1980.,5730.,6660.)
		if previous<990. and u>=990.: _sound(&"dive",-3.)
		if previous<6580. and u>=6580.: _sound(&"crest",-3.)
	if race==3: muffle=.45*Track.window(u,1860.,2200.,4700.,5050.)
	if race==3 and previous<5000. and u>=5000. and g.throttle:
		var locked:=hits>=3
		voice.launched="full" if locked else "go"
		g.arcade.event.emit(&"scene",&"loaded" if locked else &"catapult",g.distance,g.pilot.lateral,0.)
		g.arcade.extend_burst(&"express",2.42 if locked else .79)
		_sound(&"catapult",-2.)
		result="磁拖满载   ·   母舰弹射" if locked else "母舰弹射"
		flash=1.82
	if flash>0. and not lit: hint=result
	previous_x=g.pilot.lateral
	tap_left=maxf(0.,tap_left-dt)

func radio() -> void:
	if race in range(8) or special: voice.step(self)

func advance() -> void:
	if race in range(8): u=g.distance-origin
	art.advance()
	album.watch(self)

func finish() -> void:
	if race<0: return
	if won:
		g.story.stars|=1<<race
		if race<8 and g.ui.gallery.playing and not g.demo:g.ui.gallery.trial_stars|=1<<race
	album.finish(self)
	print("NIGHT race=",race," hits=",hits,"/",target_count()," bonus=",gained," stars=",g.story.stars," split=",snappedf(echo.split,.001)," delta=",snappedf(echo.delta,.001))
