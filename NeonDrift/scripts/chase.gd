extends Camera3D

const Track = preload("res://scripts/track.gd")
var punch:=0.
var launch:=0.
var flow_speed:=0.
var wind := 0.
var hyper := 0.
var sprint := 0.
var nitro_zoom := 0.
var height := 0.
var drift := 0.
var offset := 0.
var tilt := 0.
var shake_strength := 1.
var finish_view := Transform3D.IDENTITY
# The animation specifies horizontal FOV at 16:9. Preserve vertical framing.
var reference_fov := 75.
func _frame_view() -> void:
	var view := get_viewport().get_visible_rect().size
	var ratio := maxf(1.,view.x*9./(view.y*16.))
	fov = rad_to_deg(2.*atan(tan(deg_to_rad(reference_fov)*.5)*ratio))

var finish_fov := 75.

func start_finish() -> void:
	finish_view = transform
	finish_fov = reference_fov

func finish_shot(hull:Transform3D,t:float,entry_x:float,link:bool) -> void:
	# Swing in from the open side of the road. The origin moves with
	# the pilot, so the camera arc stays on the bank even in a bend.
	var side := -signf(entry_x) if absf(entry_x)>1. else (1. if link else -1.)
	var sweep := smoothstep(.06,1.,t)
	var angle := side*lerpf(.34,1.42,sweep)
	var eye := Vector3(sin(angle)*8.8,2.8-1.15*sweep,cos(angle)*8.8)
	var aim := Vector3(0.,1.44,-.42)
	var shot := Transform3D(Basis.looking_at(aim-eye),eye)
	var blend := smoothstep(0.,.53,t)
	transform = finish_view.interpolate_with(hull*shot,blend)
	reference_fov = lerpf(finish_fov,58.-5.*sweep,blend)
	_frame_view()

func grid_shot(track:Basis,seconds:float,link:bool) -> void:
	# Sweep from a high view of the grid down to the rear quarter, then
	# settle into the live chase view before the final start light.
	var drop := smoothstep(-Track.Book.GRID_SECONDS-.35,1.1,seconds)
	var settle := smoothstep(.1,2.38,seconds)
	var side := -1. if link else 1.
	# The fourth rival sits six metres back on the right. Clear its fins.
	var close := Vector3(-4.6,2.2,7.7) if link else Vector3(5.7,3.8,10.)
	var eye := Vector3(side*8.,8.4,20.).lerp(close,drop)
	var aim := Vector3(0.,lerpf(2.4,1.64,drop),lerpf(-5.,-1.,drop))
	var shot := Transform3D(track*Basis.looking_at(aim-eye),track*eye)
	transform = shot.interpolate_with(transform,settle)
	reference_fov = lerpf(lerpf(62.,53.,drop),reference_fov,settle)
	_frame_view()

# Keep the field of view open while carrying speed from nitro into a strip.
# Blend out with the actual coast so steering is readable at the exit.
func update_speed(speed:float,dt:float,manual:bool,flow:bool,on_strip:bool,nitro:=false) -> void:
	# Manual injection gets its own lens pull even when FLOW has opened the FOV.
	nitro_zoom=move_toward(nitro_zoom,1. if nitro else 0.,dt*(5. if nitro else 2.5))
	var pace:=smoothstep(128.,246.,speed)
	var zoom:=1. if manual or flow else minf(hyper,.84*pace)
	if on_strip: zoom=maxf(zoom,pace)
	hyper=move_toward(hyper,zoom,dt*(2.05 if on_strip else (1.35 if manual else 2.8)))
	var target:=smoothstep(182.,330.,speed) if on_strip else minf(sprint,.65*smoothstep(221.,330.,speed))
	sprint=move_toward(sprint,target,dt*(2.55 if on_strip else 1.6))

func follow(course: Track, s: float, x: float, velocity: float, ratio: float, dt: float, crash_time := -1., boost := 0., damage := 0.) -> void:
	if dt==0.: punch=0.
	var blend := 1.0 if dt == 0.0 else 1.-exp(-6.6*dt)
	var tumbling := smoothstep(0.,.48,crash_time)
	var shake := exp(-crash_time*6.0) if crash_time >= 0. else 0.0
	shake += smoothstep(1.21,1.5,damage)*.54
	shake *= shake_strength
	var shake_age := crash_time if crash_time>=0. else 1.5-damage
	reference_fov = 75.+27.*smoothstep(0.,1.,hyper)+8.*sprint+tumbling*4.+launch*4.1*(1.-hyper)
	reference_fov += 7.*smoothstep(0.,1.,nitro_zoom)
	offset = lerpf(offset,x+velocity*.045,blend)
	var center := course.frame(s)
	var lift := course.depth(s)
	var pull:=(launch*1.16+flow_speed*.58)*shake_strength if dt>0. and crash_time<0. else 0.
	var side:=course.branch(s,x)
	var open:=course.interchange(s)
	var survey:=open*Track.window(s,course.fork-360.,course.fork-170.,course.fork-70.,course.fork+70.)
	var flyby:=0.
	var overlook_ship:=0.
	if open>0. and course.freight:
		var range_to_ship:float=(course.fork+course.merge)*.5-s
		flyby=Track.window(range_to_ship,-46.,80.,266.,492.)*(1.-smoothstep(11.,20.,absf(x)))
		overlook_ship=Track.window(range_to_ship,-132.,-3.,79.,203.)*smoothstep(13.,22.,x*course.express)
		reference_fov+=6.*flyby+4.*overlook_ship
	var fan:=maxf(course.fan(s),open)
	var dive:=Track.window(s,course.sight-140.,course.sight,course.sight_end,course.sight_end+95.) if course.delta!=0. else 0.
	var plunge:=dive if course.delta<0. else 0.
	var atrium:=open if course.atrium else 0.
	var mirror:float=get_parent().events.horizons.ceiling if is_inside_tree() else 0.
	var eclipse:float=get_parent().events.horizons.eclipse if is_inside_tree() else 0.
	reference_fov+=plunge*5.+atrium*4.
	var sweep:=Track.window(s,13050.,13200.,14200.,14400.) if course.district(s) else 0.
	var overlook:=Track.window(s,35040.,35290.,39200.,39500.) if course.district(s) else 0.
	var skyline:=0.
	if overlook>0.:
		skyline=Track.window(s,35250.,35420.,35520.,35650.)+Track.window(s,36620.,36765.,36945.,37030.)+Track.window(s,37510.,37695.,37800.,37940.)
		skyline+=1.22*Track.window(s,38330.,38510.,39000.,39210.)
	var length:=11.65-ratio*.4+tumbling*2.3+boost*.72-wind*.18+punch+pull+fan*2.5+overlook*1.4
	var gorge:=Track.window(s,Track.Dusk.LIP-165.,Track.Dusk.LIP+66.,Track.Dusk.BANK-85.,Track.Dusk.BANK+120.) if course.city==0 else 0.
	var descent:=Track.window(s,3690.,3910.,4960.,5190.) if course.city==0 else 0.
	length+=gorge*5.8+descent*1.4
	reference_fov+=gorge*5.+descent*3.
	# Compensate for the wider lens to keep the ship prominent.
	length-=sprint*2.75
	length+=mirror*9.6+eclipse*2.5+atrium*(3.8+survey*4.4)+dive*1.45
	if side!=0. and course.overhead(s):
		# Follow the local up vector, including at both vertical tangents.
		# No Euler roll wrap. Keep the boom attached to the hull's section.
		var deck:=course.frame(s,x,side)
		var ahead:=minf(course.skyway.ahead(s,side,22.),Track.Skyway.JOIN)-s
		var nose:=course.frame(s+ahead,x,side)
		var lean:=clampf(offset-x,-1.35,1.35)
		var sx:=sin(shake_age*87.)*shake*.095+sin(s*.37)*(boost*.022+wind*.018)*shake_strength
		var sy:=cos(shake_age*69.)*shake*.095+cos(s*.52)*(boost*.022+wind*.018)*shake_strength
		var rise:=3.14+ratio*.45+tumbling*.38+height+overlook*1.12
		var anticipation:=Track.window(s,Track.Skyway.FORK,Track.Skyway.FORK+60.,Track.Skyway.JOIN-60.,Track.Skyway.JOIN)
		var aim:=deck.basis.slerp(nose.basis,.36*anticipation)
		var view:=Basis.looking_at(-aim.z,deck.basis.y)
		var settle:=Track.window(s,Track.Skyway.FORK,Track.Skyway.FORK+85.,Track.Skyway.JOIN-85.,Track.Skyway.JOIN)
		tilt=lerpf(tilt,-velocity*.00265-drift*.075,blend)
		var incline:=-.081-ratio*.023-overlook*.039+skyline*.051-.042*settle-tumbling*.073
		# Let the other deck enter the top of the windshield. Keep the
		# pilot in frame and settle the view before the second hairpin.
		var crossing:=Track.window(s,38982.,39014.,39070.,39101.)
		incline+=.098*crossing
		position=deck.origin-center.origin+deck.basis*Vector3(lean+sx,rise+sy,length)
		basis=view*Basis.from_euler(Vector3(incline,-velocity*.002-side*.086*crossing,tilt*(1.-.48*settle)))
		return
	# Open the sight line through bends as the tail swings out. Fade the
	# lead on forks where the alternative deck may diverge from this one.
	var look:=lerpf(19.+ratio*14.+hyper*13.+6.*absf(drift)*(1.-fan),23.,open)
	var target_x:=offset*lerpf(.84,1.,maxf(fan,course.harbour(s)))
	var tail := course.frame(s-length,offset,side)
	var front := course.frame(s+look,target_x,side)
	var last:=course.finale(s)
	if last>=0.:
		# Keep the cockpit and the horizon continuous through both verticals.
		var spread:=0.
		for span:Vector3 in Track.Night.FLIGHTS[course.stage()]:
			spread+=Track.window(last,span.x-210.,span.x+85.,span.x+span.y-165.,span.x+span.y+160.)
		var loop:=Track.window(last,2600.,3000.,4890.,5280.) if course.stage()==2 else 0.
		var boom:=length+spread*5.8+loop*3.1
		var rise:=3.14+ratio*.45+tumbling*.38+height+spread*3.2+loop*.95
		var aim:=center.basis.slerp(front.basis,.33+.06*loop)
		var view:=Basis.looking_at(-aim.z,center.basis.y)
		var lean:=clampf(offset-x,-1.45,1.45)
		var sx:=sin(shake_age*87.)*shake*.095+sin(s*.37)*(boost*.022+wind*.018)*shake_strength
		var sy:=cos(shake_age*69.)*shake*.095+cos(s*.52)*(boost*.022+wind*.018)*shake_strength
		tilt=lerpf(tilt,-velocity*.00265-drift*.075,blend)
		position=center.basis*Vector3(x+lean+sx,rise+sy,boom)
		var incline:=-.081-ratio*.023-spread*(.015 if course.stage()==1 else .087)
		basis=view*Basis.from_euler(Vector3(incline+loop*.025-tumbling*.073,-velocity*.002,tilt))
		reference_fov+=spread*4.+loop*5.
		# Show the underside of the planet between contacts, returning to
		# chase view before the next electrode. Respect reduced camera motion.
		if loop>0. and shake_strength>0.:
			var orbit:=Track.window(last,3130.,3350.,3470.,3700.)*minf(1.,shake_strength)
			var pivot:=Vector3(x,1.25+height,0.)
			var arc_eye:=Vector3(clampf(x-15.,-11.35,8.),6.7+height,9.5)
			var frame:=center.basis*Basis.looking_at(pivot-arc_eye,Vector3.UP)
			position=position.lerp(center.basis*arc_eye,orbit)
			basis=basis.slerp(frame,orbit)
			reference_fov=lerpf(reference_fov,80.,orbit)
		return
	if open>0.:
		# Aim along the chosen deck, even while the lagging camera crosses
		# the seam. Keep both alternative ramps in view before commitment.
		var back_x:=x+clampf(offset-x,-1.7,1.7)
		var guide:=signf(x) if absf(x)>Track.HALF else 0.
		var back:=course.frame(s-length,back_x,guide)
		var nose:=course.frame(s+look,back_x,guide)
		# Blend the booms, including the first and last few metres when
		# only one end of the boom is over a separated road section.
		tail=tail.interpolate_with(back,open)
		front=front.interpolate_with(nose,open)
	# The camera's lagging offset must not choose a different road.
	if course.overhead(s-length): tail=course.frame(s-length).translated_local(Vector3.RIGHT*offset)
	if course.overhead(s+look): front=course.frame(s+look).translated_local(Vector3.RIGHT*target_x)
	position = tail.origin-center.origin+tail.basis.y*(3.14+ratio*.45+tumbling*.38+lift*.63+.24*sprint+height+fan*2.15+overlook*1.12)
	position+=tail.basis.y*(-flyby*1.49+overlook_ship*8.55)
	position+=tail.basis.y*(survey*(3.45+4.8*atrium)+plunge*1.6)
	position+=tail.basis.y*(mirror*3.27)
	position+=tail.basis.y*(descent*1.6+gorge*4.1)
	position += tail.basis*Vector3(sin(shake_age*87.),cos(shake_age*69.),0)*shake*.124
	position += tail.basis*Vector3(sin(s*.37),cos(s*.52),0)*(boost*.036+wind*.029)*shake_strength
	var dir := (front.origin-tail.origin).normalized()
	var pitch_limit:=.113+.115*maxf(overlook,maxf(fan,sweep))+.23*open+.44*dive
	if course.city==0: pitch_limit=.69
	var pitch := clampf(asin(dir.y),-pitch_limit,pitch_limit)
	pitch-=descent*.065+gorge*.18
	pitch+=.022*sprint+mirror*.094+eclipse*.057
	var heading := atan2(-dir.x,-dir.z)
	tilt = lerpf(tilt,atan2(center.basis.x.y,center.basis.y.y)*.87-velocity*.00265-drift*.075,blend)
	rotation = Vector3(pitch-.081-ratio*.023-tumbling*.073-lift*.055-fan*.096-overlook*.039+skyline*.051+open*.051+flyby*.161-overlook_ship*.461-survey*(.071+.12*atrium)-.055*plunge,heading-velocity*.002,
		tilt+sin(shake_age*163.)*shake*.023)
	_frame_view()
