extends Node3D
## The course constantly changes origin. Sample the light sources in track space
## instead of accumulating a world voxel history across 50 m origin shifts.
const Geo=preload("res://scripts/geometry.gd")
const Track=preload("res://scripts/track.gd")
var air:=Geo.paint(preload("res://shaders/airflow.gdshader"))
var ground: Array[FogVolume]=[]
var mouth: Array[SpotLight3D]=[]
var flash:FogVolume
var timer:=-100.
var previous:=-10.
var intensity:=0.
var last_gate:=-100.
var last_time:=-1.
var high:=true

func _volume(label:StringName,size:Vector3,ink:Color) -> FogVolume:
	var fog:=FogVolume.new()
	fog.name=label
	fog.size=size
	fog.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var tint:=FogMaterial.new()
	tint.albedo=ink
	tint.edge_fade=.77
	fog.material=tint
	add_child(fog)
	return fog

func _ready() -> void:
	var mesh:=Geo.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=892314
	for i in 730:
		var c:=Color(rng.randf(),rng.randf(),rng.randf())
		var p:=Vector3(c.r,c.g,c.b)
		mesh.quad(p,p+Vector3.RIGHT*.001,p+Vector3(.001,.001,0.),p+Vector3.UP*.001,c,0 if i<475 else (1 if i<663 else 2))
	Geo.place(self,"Airstream",mesh.mesh(air)).extra_cull_margin=115.
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()=="gl_compatibility": return
	for i in 4:
		ground.append(_volume("Stratum%d"%i,Vector3(33.,3.4,49.),Color("8174c4")))
	flash=_volume("PressureWave",Vector3(22.,6.,8.),Color("60ffdf"))
	for i in 2:
		var light:=SpotLight3D.new()
		light.name="Threshold%d"%i
		light.light_color=Color("64e5ff") if i==1 else Color("ff257d")
		light.light_specular=.035
		light.spot_range=24.
		light.spot_angle=15.5
		light.spot_attenuation=1.1
		light.light_volumetric_fog_energy=7.1
		add_child(light)
		mouth.append(light)

func quality(full:bool) -> void:
	high=full
	for fog in ground: fog.visible=full
	if flash: flash.visible=full
	for spot in mouth: spot.visible=false
	air.set_shader_parameter("full",high)

func advance(game,s:float,time:float,wet:float,gate:float) -> void:
	var road=game.road
	var course:Track=road.course
	var arm:=course.branch(s,game.pilot.lateral)
	transform=course.frame(s,arm*Track.WING)
	transform.origin-=road.center.origin
	if s<previous or time<last_time or absf(s-previous)>100.:
		timer=-100.
		last_gate=-100.
		intensity=0.
	if gate>.88 and last_gate<s-40.:
		timer=time
		last_gate=s
	var age:=maxf(0.,time-timer)
	intensity=(1.-smoothstep(.01,.48,age))
	previous=s
	last_time=time
	air.set_shader_parameter("station",fposmod(s,72.))
	air.set_shader_parameter("clock",time)
	air.set_shader_parameter("speed",clampf(game.speed/142.,0.,1.))
	air.set_shader_parameter("boost",game.arcade.intensity)
	air.set_shader_parameter("rain",wet)
	air.set_shader_parameter("burst",intensity)
	air.set_shader_parameter("pilot",game.pilot.lateral-arm*Track.WING)
	air.set_shader_parameter("spray",Vector3(
		1.-smoothstep(.05,.76,game.pilot.air+game.pilot.deck),
		smoothstep(.04,.43,game.pilot.slide),clampf(game.pilot.velocity/22.,-1.,1.)))
	if not high or not flash: return
	flash.visible=intensity>.002
	if flash.visible:
		flash.position=Vector3(0,.92,age*13.)
		flash.size=Vector3(20.+age*22.,3.+age*9.,6.+age*21.)
		flash.material.density=.055*intensity
		flash.material.emission=Color(.003,.261,.139)*intensity
	var threshold:=-1.
	for i in 4:
		var at:=s+4.+i*23.
		var f:=course.frame(at,arm*Track.WING)
		var depression:=maxf(0.,course.frame(at+14.,arm*Track.WING).origin.y+course.frame(at-14.,arm*Track.WING).origin.y-2.*f.origin.y)
		f.origin-=road.center.origin
		var fog:=ground[i]
		fog.global_transform=f.translated_local(Vector3(0,-.66,0))
		fog.material.density=.0041+wet*.0068+minf(.029,depression*.052)+.003*course.light(at)
	for j in 3:
		var pos:float=floorf(s/50.)*50.+j*50.
		if pos-s> -10. and course.kind(pos-1.)!=Track.TUNNEL and course.kind(pos+1.)==Track.TUNNEL:
			threshold=pos
			break
	for j in 2:
		var spot:=mouth[j]
		spot.visible=threshold>0.
		if spot.visible:
			var f:=course.frame(threshold)
			f.origin-=road.center.origin
			var sign_x:=1. if j==1 else -1.
			spot.global_transform=f.translated_local(Vector3(sign_x*7.25,7.95,-.64))
			spot.look_at(f*Vector3(sign_x*2.1,.14,7.9),f.basis.y)
			spot.light_energy=32.*smoothstep(-10.,0.,threshold-s)*(1.-smoothstep(51.,94.,threshold-s))
