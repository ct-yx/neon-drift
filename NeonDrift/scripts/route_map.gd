extends RefCounted
# Sample a private road buffer so previewing distant turns never advances gameplay RNG.
const Track = preload("res://scripts/track.gd")
const AREA := Rect2(63,212,222,360)
var key := []
var path := PackedVector2Array()
var forks := PackedVector2Array()
var start := 0.
var end := 0.
var step := 0.

func _build(course:Track, first:float, last:float, local:bool) -> void:
	start = first
	end = last
	var count := 120 if local else 480
	step = (end-start)/count
	var sampler := Track.new()
	sampler.story = course.story
	sampler.link = course.link
	sampler.set_city(course.city)
	sampler.reset(course.seed_value, start)
	var bounds := Rect2()
	var previous := false
	var fork_indices := []
	path.resize(count+1)
	forks.clear()
	for i in count+1:
		var station := start+i*step
		var at := roundi(station/Track.STEP)
		if at>sampler.tail:
			sampler.anchor = sampler.tail
			sampler._fill()
		var idx := posmod(at,Track.SIZE)
		path[i] = Vector2(sampler.points_x[idx],sampler.points_z[idx])
		bounds = Rect2(path[i],Vector2.ZERO) if i==0 else bounds.expand(path[i])
		var fork := course.split(station)
		if fork and not previous: fork_indices.append(i)
		previous = fork
	# Exaggerate lateral displacement on long, nearly straight highways.
	var scale := (AREA.size-Vector2(46,54))/bounds.size.max(Vector2.ONE)
	scale.x = minf(scale.x,scale.y*(2. if local else 15.))
	for i in path.size():
		path[i] = AREA.get_center()+(path[i]-bounds.get_center())*scale
	for i in fork_indices: forks.append(path[i])

func _point(s:float) -> Vector2:
	var t := clampf((s-start)/step,0.,path.size()-1.)
	var i := mini(floori(t),path.size()-2)
	return path[i].lerp(path[i+1],t-i)

func paint(hud:Control, game) -> void:
	var road:Track = game.road.course
	var local:bool = not game.story.active or game.boss()
	var s:float = game.distance
	var first:float = maxf(0.,floorf(s/100.)*100.-300.) if local else game.story.offset
	if not local and road.link<0 and road.city==0: first = Track.Book.START
	var last:float = first+1300. if local else game.story.offset+Track.Book.FINISH
	var route := [first,last,road.city,road.link,road.seed_value,road.story]
	if key!=route:
		key = route
		_build(road,first,last,local)
	var ink := Color(.018,.022,.09,.71)
	var cyan := Color("55faff")
	hud.draw_rect(AREA,Color(ink,.32))
	for x in [-1,1]:
		for y in [-1,1]:
			var corner := AREA.get_center()+AREA.size*Vector2(x,y)*.5
			hud.draw_polyline(PackedVector2Array([corner-Vector2(0,18*y),corner,corner-Vector2(18*x,0)]),Color(cyan,.67),2.,true)
	for i in range(1,12):
		var tick := AREA.position+Vector2(0,AREA.size.y*i/12.)
		hud.draw_line(tick,tick+Vector2(9 if i%3==0 else 4,0),Color(cyan,.5),1.6,true)
	hud.draw_polyline(path,Color(ink,.64),9.,true)
	hud.draw_polyline(path,Color("c3c9ed"),3.5,true)
	var n := clampi(floori((s-start)/step),0,path.size()-1)
	if n>0: hud.draw_polyline(path.slice(0,n+1),cyan,5.,true)
	for p in forks:
		hud.draw_arc(p,8.,0.,TAU,12,Color("ffc45c"),3.,true)
	if not local: hud.draw_line(path[-1]-Vector2(12,0),path[-1]+Vector2(12,0),Color.WHITE,5.)
	for car in game.traffic.rivals:
		if car.live and car.active and car.s>=start and car.s<=end:
			hud.draw_circle(_point(car.s)+Vector2(car.x*.8,0.),6.,Color("ff598f"))
	var here := _point(s)
	var dir := (_point(s+step)-_point(s-step)).normalized()
	var side := dir.orthogonal()*10.
	hud.draw_circle(here,16.,ink)
	hud.draw_colored_polygon(PackedVector2Array([here+dir*15.,here-dir*9.+side,here-dir*9.-side]),cyan)
