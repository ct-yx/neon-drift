extends RefCounted
const Track = preload("res://scripts/track.gd")
const CENTER := Vector2(162,162)
const RADIUS := 134.
const BEHIND := 300.
const AHEAD := 1000.
const STEP := 4.*Track.STEP
const SCALE := (RADIUS-23.)*2./(BEHIND+AHEAD)
const MAX_ZOOM := 1.35
const CYAN := Color("65efff")
const INK := Color(.014,.025,.065,.58)

var path := PackedVector2Array()
var forks := PackedFloat32Array()
var start := 0.
var end := 0.
var origin := Vector2.ZERO
var zoom := 1.
var view_start := 0.
var view_end := 0.

# Keep the part already driven as the highway recycles its buffer. Sample the
# same centerline the race uses, at equal scale in both directions.
func _update(road:Track,s:float,finish:float) -> void:
	var first := floorf((s-BEHIND)/STEP)*STEP
	if path.is_empty() or first>end or s<start:
		zoom = 1.
		path.clear()
		forks.clear()
		start = minf(floorf(s/STEP)*STEP,finish)
		end = start-STEP
	if first>start and first<=end:
		path = path.slice(roundi((first-start)/STEP))
		start = first
	while not forks.is_empty() and forks[0]<start: forks.remove_at(0)
	var last := minf(ceilf((s+AHEAD)/STEP)*STEP,finish)
	while end+STEP<=last:
		end += STEP
		var i := posmod(roundi(end/Track.STEP),Track.SIZE)
		path.append(Vector2(road.points_x[i],road.points_z[i]))
		if road.split(end) and not road.split(end-STEP): forks.append(end)

# Measure changes of direction, not lateral distance. A diagonal straight
# therefore stays zoomed out. Look ahead and ease out more slowly after bends.
func _zoom_to_road(s:float,dt:float) -> void:
	var curve := 0.
	for i in 4:
		var at := s+i*80.
		var incoming := _sample(at)-_sample(at-80.)
		var outgoing := _sample(at+80.)-_sample(at)
		if incoming.length_squared()<25. or outgoing.length_squared()<25.: continue
		var turn := absf(incoming.angle_to(outgoing))
		curve = maxf(curve,turn*(1.-.18*i))
	var target := lerpf(1.,MAX_ZOOM,smoothstep(.035,.21,curve))
	var speed := 3.8 if target>zoom else 1.8
	zoom = lerpf(zoom,target,1.-exp(-speed*dt))
	view_start = maxf(start,s-BEHIND/zoom)
	view_end = minf(end,s+AHEAD/zoom)
	origin = _sample((view_start+view_end)*.5)

func _sample(s:float) -> Vector2:
	var t := clampf((s-start)/STEP,0.,path.size()-1.)
	var i := floori(t)
	if i>=path.size()-1: return path[-1]
	return path[i].lerp(path[i+1],t-i)

func _point(s:float) -> Vector2:
	return CENTER+(_sample(s)-origin)*SCALE*zoom

func paint(hud:Control, game) -> void:
	var s:float = game.distance
	var finish:float = game.story.offset+Track.Book.FINISH if game.story.active and not game.boss() else INF
	_update(game.road.course,s,finish)
	_zoom_to_road(s,hud.get_process_delta_time())
	hud.draw_circle(CENTER,RADIUS,INK,true,-1.,true)
	hud.draw_arc(CENTER,RADIUS,0.,TAU,96,Color(CYAN,.67),2.,true)
	var lo := floori((view_start-start)/STEP)
	var hi := ceili((view_end-start)/STEP)
	var scale := SCALE*zoom
	var line := Transform2D(0.,Vector2.ONE*scale,0.,CENTER-origin*scale)*path.slice(lo,hi+1)
	line[0] = _point(view_start)
	line[-1] = _point(view_end)
	if line.size()>1: hud.draw_polyline(line,Color("f2f6ff"),4.,true)
	var n := clampi(floori((s-start)/STEP)-lo,0,line.size()-1)
	if n>0: hud.draw_polyline(line.slice(0,n+1),Color("5799ac"),4.,true)
	for at in forks:
		if at>=view_start and at<=view_end: hud.draw_circle(_point(at),5.,Color("ffcf76"),true,-1.,true)
	if view_end>=finish: hud.draw_line(line[-1]-Vector2(9,0),line[-1]+Vector2(9,0),Color.WHITE,4.)
	var here := _point(s)
	for car in game.traffic.rivals:
		if car.live and car.active and car.s>=view_start and car.s<=view_end:
			var dot := _point(car.s)
			if dot.distance_to(here)<16.: dot.x += 16. if car.x>=0. else -16.
			hud.draw_circle(dot,5.,Color("ff5267"),true,-1.,true)
	var dir := (_point(s+STEP)-_point(s-STEP)).normalized()
	if dir.is_zero_approx(): dir = Vector2.UP
	var side := dir.orthogonal()*10.
	hud.draw_circle(here,13.,INK,true,-1.,true)
	hud.draw_colored_polygon(PackedVector2Array([here+dir*15.,here-dir*9.+side,here-dir*9.-side]),CYAN)

	# Read the same start and finish as the race bar, including connector stages.
	var caption := "%.1f km" % (s/1000.)
	if is_finite(finish):
		caption = "%d%%" % floori(game.story.progress(s)*100.)
	elif game.boss():
		return # The final duel has no distance-based finish.
	var font:Font = game.ui.lean
	var pos := CENTER+Vector2(RADIUS+18.,12.)
	var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,36).x
	hud.draw_rect(Rect2(pos-Vector2(10.,37.),Vector2(width+24.,49.)),INK)
	hud.draw_line(pos+Vector2(-10.,-37.),pos+Vector2(-10.,12.),CYAN,3.)
	hud.draw_string(font,pos,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,36,Color.WHITE)
