extends Node3D
## Local lights are attached to the same route frames that bend the meshes.
## Pool entries are reused after rebase. Dynamic emitters get priority.
const Track = preload("res://scripts/track.gd")
const Book = preload("res://scripts/story.gd")
const ICE := Color("18dcff")
const PINK := Color("ff1676")
const MINT := Color("17ffac")
const LASER := Color("ff243d")
const GOLD := Color("ff864a")
const END := [GOLD,ICE,Color("df56ff"),Color("ffba6f")]
const POOL := 88
var game
var air:=preload("res://scripts/atmosphere.gd").new()
var key := DirectionalLight3D.new()
var lamps: Array[OmniLight3D] = []
var finishes: Array[ShaderMaterial] = []
var sources := PackedVector4Array()
var count := 0
var active := 0
var reflections := 0
var high := true
var low := false
var applied := false
var env: Environment
var limit := 0
var surface_flash := 0.
var spots: Array[SpotLight3D] = []
var scattering := ShaderMaterial.new()
var shafts := MeshInstance3D.new()

func setup(root) -> void:
	game = root
	air.name="RoadAir"
	add_child(air)
	env = game.sky.environment
	key.name = "SolarKey"
	add_child(key)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = .24
	key.directional_shadow_max_distance = 138.
	key.directional_shadow_blend_splits = true
	key.shadow_normal_bias = .30
	key.shadow_bias = .045
	key.shadow_blur = 1.12
	key.light_angular_distance = .48
	key.light_volumetric_fog_energy = .31
	key.light_specular = .019
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("707cba")
	env.ambient_light_energy = .64
	env.ambient_light_sky_contribution = 0.
	env.ssr_max_steps = 64
	env.ssr_depth_tolerance = .38
	env.ssr_fade_in = .20
	env.ssr_fade_out = 1.4
	env.ssao_radius = 1.12
	env.ssao_intensity = 3.25
	env.ssao_power = 1.55
	env.ssao_detail = 1.18
	env.ssao_light_affect = .59
	env.volumetric_fog_length = 78.
	env.volumetric_fog_detail_spread = 1.8
	env.volumetric_fog_ambient_inject = .12
	env.volumetric_fog_albedo = Color("b1bce7")
	env.volumetric_fog_anisotropy = .64
	env.volumetric_fog_sky_affect = 0.
	# The moving origin invalidates temporal history every 50 m.
	env.volumetric_fog_temporal_reprojection_enabled = false
	env.tonemap_white = 5.6
	env.glow_hdr_threshold = 1.36
	env.glow_hdr_scale = 1.46
	env.glow_strength = .76
	env.glow_bloom = .003
	env.ssil_radius = 2.8
	env.ssil_intensity = 1.32
	env.ssil_sharpness = .89
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	scattering.shader = preload("res://shaders/solar_scatter.gdshader")
	scattering.render_priority = -10
	quad.material = scattering
	shafts.mesh = quad
	shafts.name = "SolarScatter"
	shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shafts.extra_cull_margin = 800.
	game.camera.add_child(shafts)
	# WebGL specializes programs for each light combination. Use the existing
	# neon point lights in tunnels instead of switching shadowed spots per tile.
	for i in (0 if OS.has_feature("web") else 4):
		var spot := SpotLight3D.new()
		spot.name = "CrossLight%d"%i
		spot.light_bake_mode = Light3D.BAKE_DISABLED
		spot.spot_range = 25.
		spot.spot_angle = 28.
		spot.spot_angle_attenuation = 1.25
		spot.spot_attenuation = 1.14
		spot.light_volumetric_fog_energy = 1.82
		spot.light_specular = .64
		spot.shadow_enabled = true
		spot.shadow_bias = .025
		spot.shadow_normal_bias = .28
		spot.shadow_blur = 1.25
		spot.hide()
		add_child(spot)
		spots.append(spot)
	for i in POOL:
		var lamp := OmniLight3D.new()
		# Reserve layer 20 for the isolated chapter shader warmup.
		if OS.has_feature("web"): lamp.light_cull_mask &= ~(1<<19)
		lamp.name = "Bounce%02d"%i
		lamp.visible = false
		lamp.omni_attenuation = 1.48
		lamp.light_specular = .52
		lamp.light_bake_mode = Light3D.BAKE_DISABLED
		add_child(lamp)
		lamps.append(lamp)
	sources.resize(12)
	var paints:=PackedVector3Array()
	for color:Color in game.traffic.COLORS:
		var linear:=color.srgb_to_linear()
		paints.append(Vector3(linear.r,linear.g,linear.b))
	game.road.asphalt.set_shader_parameter("team_colors",paints)
	for mat in [game.pilot.coat,game.traffic.art.fleet,game.traffic.art.enamel,game.road.enamel,game.vistas.paint]:
		finishes.append(mat)
	for mat in game.traffic.art.liveries.values():
		finishes.append(mat)
	game.pilot.shell.get_node("Monocoque").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	game.pilot.coat.set_shader_parameter("hero",true)
	for actor in game.traffic.actors:
		actor.shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	for b in game.road.barriers:
		b.shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	for g in game.vistas.finishes:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

func quality(full: bool, light:=false) -> void:
	if applied and high==full and low==light: return
	low=light
	applied = true
	high = full
	limit = 8 if low else (POOL if high else 38)
	if DisplayServer.get_name()=="headless": return
	game.hud.use_light_lens(low)
	game.pilot.light_sparks=low
	key.shadow_enabled=not low
	for i in range(limit,active): lamps[i].hide()
	air.quality(high)
	env.ssr_enabled = high
	env.ssil_enabled = high
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = .12 if high else .24
	key.directional_shadow_split_2 = .30
	key.directional_shadow_split_3 = .60
	for i in 4:
		var tile = game.road.tiles[i]
		for part in [tile.siding,tile.detail,tile.ribs]+tile.wings:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	env.ssao_enabled = high
	env.volumetric_fog_enabled = high
	key.directional_shadow_max_distance = 138. if high else 65.
	get_viewport().msaa_3d = Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED
	if RenderingServer.get_current_rendering_method()!="gl_compatibility":
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	game.road.asphalt.set_shader_parameter("full",high)
	for mat in finishes: mat.set_shader_parameter("full",high)

func _lamp(f: Transform3D, offset: Vector3, rgb: Color, power: float, reach: float, mist:=.34) -> void:
	if count>=limit or power<.003: return
	var l := lamps[count]
	l.position = f*offset
	l.light_color = rgb
	l.light_specular=.39 if offset.y>.92 else .12
	l.omni_attenuation=1.48
	l.light_energy = power
	l.light_volumetric_fog_energy = mist*.37
	l.omni_range = reach
	if not l.visible: l.show()
	count += 1

func _image(x: float, d: float, h: float, kind: float) -> void:
	if reflections>=sources.size() or (low and reflections>=4): return
	sources[reflections] = Vector4(x,d,h,kind)
	reflections+=1

func _emitters(s: float, pilot) -> void:
	var car: Transform3D = pilot.shell.global_transform
	var engine_tint:=Color("ffbd42") if game.arcade.flow_left>0. else PINK
	for side: float in [-1.,1.]:
		_lamp(car,Vector3(side*1.08,-.37,.6),ICE,1.74,3.65,.14)
		_lamp(car,Vector3(side*1.23,.01,2.64),engine_tint,.57+pilot.power*.63,3.7,.68)
	_lamp(car,Vector3(0,.036,2.7),engine_tint,.41+pilot.power*.51,3.,.45)
	var road=game.road
	var events=game.events
	events.works.lamps(self,s)
	events.horizons.lamps(self,s)
	if events.active and events.active.kind==events.TIDE:
		var e=events.active
		for ahead in [0.,13.,31.,53.]:
			var u:float=(s+ahead-e.start)/e.length
			if u<0. or u>1.: continue
			var xy:Vector2=events.streams(u)
			var glow:Transform3D=road.global_transform*road.course.frame(s+ahead,xy.x)
			_lamp(glow,Vector3.UP*.76,events.AQUA,5.3,6.8,.65)
			if xy.y-xy.x>1.:
				_lamp(glow,Vector3(xy.y-xy.x,.76,0.),Color("36bcff"),5.3,6.8,.65)
	elif events.active and events.active.kind==events.DROP:
		if events.carrier.ferry.visible:
			_lamp(events.carrier.ferry.global_transform,Vector3.DOWN*4.55,events.GOLD,39.,13.5,1.25)
		for gem in events.carrier.cargo:
			if gem.visible: _lamp(gem.global_transform,Vector3.ZERO,events.GOLD,4.6,5.7,.62)
	if events.strength>.01:
		_lamp(car,Vector3(0.,-.33,1.2),events.accent,events.strength*6.5,4.3)
	if road.flyover.visible:
		var u:float=s-road.HIGH
		for bar:float in road.HURDLES:
			var gap:=bar-u
			if gap> -11. and gap<68.:
				var glow:=smoothstep(-11.,-3.,gap)*(1.-smoothstep(43.,68.,gap))
				for side:float in [-1.,1.]:
					_lamp(road.flyover.global_transform,Vector3(4.2+side*2.32,road.elevation(bar)+1.,-bar+.25),Color("30ffb1") if side==road.opening(bar) else LASER,glow*3.7,4.8,.23)
		var gems:=PackedVector3Array()
		for cell:MeshInstance3D in road.sky_cells:
			var at:float=-cell.position.z
			var d:=at-u
			if d>83.:break
			if not cell.visible or d< -12.:continue
			cell.rotation.y=s*.014+at*.17
			_lamp(cell.global_transform,Vector3.DOWN*.42,ICE,1.28,4.8,.32)
			gems.append(Vector3(cell.position.x-4.2,at,cell.position.y-road.elevation(at)))
		road.deck_finish.set_shader_parameter("gem_count",gems.size())
		gems.resize(8)
		road.deck_finish.set_shader_parameter("gems",gems)
		road.deck_finish.set_shader_parameter("speed",game.speed if pilot.upper else 0.)
		road.deck_finish.set_shader_parameter("ship",Vector3(pilot.lateral-4.2,u,pilot.air if pilot.upper else 50.))
	for a in game.traffic.actors:
		if not a.active or not a.live or a.touched: continue
		var d: float = a.s-s
		if d< -12. or d>97.: continue
		var f: Transform3D = a.root.global_transform
		if a.portal:
			if a.hot:
				_lamp(f,Vector3(a.x,3.2,0.),MINT,5.4,6.8,.58)
				for side:float in [-1.,1.]:
					_lamp(f,Vector3(a.x+side*5.6,1.,0.),LASER,5.6,5.3,.75)
		elif a.kind==&"laser":
			_lamp(f,Vector3(a.x,1.25,0),LASER,9.6,8.2,2.8)
			_lamp(f,Vector3(a.x,4.7,0),PINK,8.4,8.2,2.8)
			_image(a.x,d,4.8,1.)
		elif a.kind==&"wall":
			_lamp(a.wall.body.global_transform,Vector3(0,.2,1.15),PINK,5.,6.8,.45)
			_image(a.x,d,1.9,2.)
		else:
			if a.ramp_truck:
				var ramp_pos:=Vector3(0.,.28,6.16)
				var glow:float=1.-a.ramp.transparency
				_lamp(f,ramp_pos,MINT,glow*2.9,4.3,.16)
			var tint: Color = ICE if a.kind==&"racer" else (GOLD if a.kind==&"patrol" else (MINT if a.ramp_truck else PINK))
			if a.grid>=0: tint=a.livery
			var back: float = a.depth*.92
			_lamp(f,Vector3(0.,-.33,back),tint,3.25,5.4,.61)
			var code:float=-(1.+a.grid) if a.grid>=0 else (4. if a.kind==&"patrol" else 2.)
			if a.deck<1.: _image(a.x,d-back,1.35+a.air,code)
	for item in game.traffic.items:
		if not item.active: continue
		var d: float = item.s-s
		if d< -12. or d>85.: continue
		var f: Transform3D = item.mesh.global_transform
		if item.kind==&"gate":
			for j in 5:
				_lamp(f,Vector3((j-2)*4.58,5.55 if j in [1,2,3] else 2.7,0),MINT,14.,10.,1.22)
			_image(item.x,d,5.9,5.)
			if not game.road.course.split(item.s) or absf(item.x-pilot.lateral)<Track.HALF:
				surface_flash = maxf(surface_flash,1.-smoothstep(1.,9.5,absf(d)))
		elif d<56.:
			_lamp(f,Vector3.ZERO,ICE if item.kind==&"cell" else PINK,2.22,4.7,.78)
			_image(item.x,d,1.15,6. if item.kind==&"cell" else 7.)
	if game.story.active:
		for i in game.vistas.finishes.size():
			if not game.vistas.finishes[i].visible: continue
			var d:float = (0. if game.story.link else Book.LENGTH*i)+Book.FINISH-s
			if d< -18. or d>130.: continue
			var f: Transform3D = game.vistas.finishes[i].global_transform
			for j in 5:
				_lamp(f,Vector3((j-2)*5.1,6.,0),END[i],22.,18.,1.48)
			_image(0.,d,10.,8.)

func _fixtures(s: float, road, wet: float) -> void:
	var path: Track = road.course
	var dist := 123. if high else 63.
	var first := floori((s-14.)/6.25)
	for i in range(first,first+24):
		var at := i*6.25+.90
		var d := at-s
		if d>dist: break
		var k := posmod(i,8)
		if path.open_gap(at): continue
		var kind := path.kind(at)
		var fade := (1.-smoothstep(dist*.64,dist,d))*smoothstep(-14.,-8.,d)
		var f := path.frame(at)
		f.origin -= road.center.origin
		if kind==Track.TUNNEL:
			var tint := PINK if k%3==0 else ICE
			_lamp(f,Vector3(0,8.3,0),tint,fade*(4.8 if high else 11.),10.,1.18)
			if high or k%2==0:
				for side: float in [-1.,1.]:
					_lamp(f,Vector3(side*(Track.HALF-.16),3.,0),tint,fade*3.2,7.2,1.02)
			continue
		if i%2!=0: continue
		at -= .9
		var arm:=path.branch(at,game.pilot.lateral)
		var width:=Track.HALF if path.split(at) else path.half_width(at)
		f=path.frame(at,arm*Track.WING)
		f.origin -= road.center.origin
		for side: float in [-1.,1.]:
			_lamp(f,Vector3(side*(width-.4),.85,0),PINK,fade*2.4,7.8)
			if i%4==2 and (high or d<39.):
				_lamp(f,Vector3(side*(width-.02),3.88,0),ICE,fade*6.9,10.,.69)
		if k==4 and kind==Track.BRIDGE:
			for side:float in [-1.,1.]:
				_lamp(f,Vector3(side*(width-.05),11.6,2.7),ICE,fade*13.,8.,.36)
		if k==4 and kind==Track.OPEN and not path.custom_span(at) and posmod(floori(at/50.),6)==1 and (not path.district(at) or at<29850. and Book.local(at)<9600.):
			_lamp(f,Vector3(0,8.,0),PINK,fade*19.,14.,1.26)
			_lamp(f,Vector3(5.,6.9,0),ICE,fade*13.,12.,1.2)
	if wet>.01:
		for idx in range(floori((s-20.)/50.),floori((s+dist)/50.)+1):
			if idx<600 or idx>=792: continue
			var part := idx%6
			if path.riverside(idx*50.):
				var at:=idx*50.+25.
				var dz:=at-s
				if dz>= -20. and dz<=dist:
					var frame:=path.frame(at,path.branch(at,game.pilot.lateral)*Track.WING)
					frame.origin-=road.center.origin
					var falloff:=smoothstep(-20.,-8.,dz)*(1.-smoothstep(dist*.64,dist,dz))
					var tone:=Color("38ffe8") if at>=37000. and at<37150. else Color("cf38ff")
					for side:float in [-1.,1.]:
						_lamp(frame,Vector3(side*(Track.HALF if path.split(at) else path.half_width(at)),6.,0),tone,falloff*19.,18.,.55)
				continue
			for side: float in [-1.,1.]:
				var j: int = game.vistas.sign_row(part,side)
				if j<0: continue
				var at := idx*50.+13.5+25.*j
				if at-s< -20. or at-s>dist: continue
				var f := path.frame(at)
				f.origin -= road.center.origin
				var tint := ICE if game.vistas.sign_art(part,side,j)%2 else PINK
				var fade := smoothstep(-20.,-8.,at-s)*(1.-smoothstep(dist*.7,dist,at-s))
				_lamp(f,Vector3(side*12.7,8.9,0.),tint,fade*14.,18.,.58)

# Diffuse returns sampled from the nearest illuminated surfaces. A separate,
# low-specular pool avoids doubling the direct highlights on the deck.
func _bounce(s:float,road,wet:float,bore:float) -> void:
	var offset:float=game.pilot.lateral
	var frame:Transform3D=road.course.frame(s,offset)
	frame.origin-=road.center.origin
	var v:float=game.vistas.light if road.course.story else 0.
	var level:=.52+.35*wet+.3*bore
	for i in 4:
		var side:=1. if i%2 else -1.
		var lane:float=side*8.15
		var at:float=s+floori(i*.5)*13.
		var f:Transform3D=road.course.frame(at,road.course.branch(at,offset)*Track.WING)
		f.origin-=road.center.origin
		var mix_color:Color=PINK.lerp(ICE,.21+.24*bore+.14*wet+.15*sin(at*.21))
		if wet>.01: mix_color=mix_color.lerp(Color("c2ecff"),clampf(v,0.,1.)*.59)
		_indirect(f,Vector3(lane,.37,0),mix_color,level*1.45)
	var wash:=PINK.lerp(ICE,.36+.4*bore)
	var power:float=.49+game.pilot.power*.52
	_indirect(frame,Vector3(0.,.15,1.07),wash,power*.31)
	if air.intensity>.004:
		_indirect(frame,Vector3(0.,.26,-1.42),MINT,air.intensity*2.88)

func _indirect(f:Transform3D,p:Vector3,tint:Color,energy:float) -> void:
	if count>=limit: return
	_lamp(f,p,tint,energy,12.6,.025)
	lamps[count-1].light_specular=.01
	lamps[count-1].omni_attenuation=.89

# Each pool slot belongs to a station, so shadows stay attached to the
# fixture while the camera moves and the origin is rebased.
func _cross_lights(s:float,road,wet:float) -> void:
	var first := floori(s/25.)-1
	for i in range(first,first+spots.size()):
		var lamp := spots[posmod(i,spots.size())]
		var at := i*25.+.90
		var gap := at-s
		var tunnel:bool = road.course.kind(at)==Track.TUNNEL
		var fade := smoothstep(-23.,-6.,gap)*(1.-smoothstep(35.,50.,gap))
		lamp.visible = high and fade>.001 and (tunnel or wet>.01)
		if not lamp.visible: continue
		lamp.shadow_enabled = gap> -13. and gap<29.
		var arm:float=road.course.branch(at,game.pilot.lateral) if road.course.overhead(at) else 0.
		var f:Transform3D = road.course.frame(at,arm*Track.WING)
		f.origin -= road.center.origin
		var side := 1. if i%2 else -1.
		lamp.position = f*Vector3(side*(7.9 if tunnel else 12.),7.45 if tunnel else 10.,0.)
		lamp.look_at(f*Vector3(-side*2.4,.05,4.),f.basis.y)
		lamp.light_color = Color("65deff") if i%2 else Color("ff357c")
		if road.course.riverside(at):
			lamp.light_color=Color("72ffed") if at>=37000. and at<37150. else (Color("83ccff") if i%2 else Color("ce41ff"))
		lamp.light_energy = fade*(67. if tunnel else 124.*wet)

func illuminate(s: float, time: float) -> void:
	if DisplayServer.get_name()=="headless": return
	var road = game.road
	var course: Track = road.course
	var scene_s:=course.scenery(s)
	var wet := Book.storm(scene_s) if course.story else 0.
	var flash: float = game.vistas.light if course.story else 0.
	var tunnel := course.light(s)
	var palette := course.colors(s)
	var reveal := smoothstep(39400.,39850.,scene_s) if course.story else 0.
	var zoom:float = game.sky.dusk.get_shader_parameter("zoom")
	var elevation := .133 if game.halo.live else .147
	var sun := Vector3(-road.center.basis.z.x*.15,lerpf(elevation*zoom,.193,reveal),-1.).normalized()
	shafts.visible = high and RenderingServer.get_current_rendering_method()!="gl_compatibility" and tunnel<.995 and wet<.995 and not game.morning and game.eclipse.death<0.
	if shafts.visible:
		scattering.set_shader_parameter("sun_axis",sun)
		scattering.set_shader_parameter("strength",(1.-tunnel)*(1.-wet)*(1.-.82*game.eclipse.dusk))
		scattering.set_shader_parameter("tint",Vector3(1.,.32,.073)*palette.x+Vector3(.065,.35,.86)*palette.y+Vector3(.7,.08,.46)*palette.z)
	_cross_lights(s,road,wet)
	key.basis = Basis.looking_at(-sun,Vector3.UP)
	key.light_color = Color("ff995e")*palette.x+Color("63ceff")*palette.y+Color("fb64cd")*palette.z
	key.light_color = key.light_color.lerp(Color("dffaff"),flash)
	key.light_energy = (3.95-3.9*tunnel)*(1.-.89*wet)+flash*2.8
	if game.halo.live:
		var cue:Vector4 = game.halo.accent
		key.light_energy*=1.-.52*cue.y+.32*cue.z+.052*game.halo.response.y
		key.light_color=key.light_color.lerp(Color("ce82fc"),cue.y*.79)
		key.light_color=key.light_color.lerp(Color("ffdb99"),cue.z*.6)
	key.light_specular = .042*(1.-tunnel)*(1.-wet)*(1.-.56*reveal)*(1.-.82*palette.y)
	key.light_specular*=1.-.84*course.fan(s)
	key.shadow_enabled = not low and (OS.has_feature("web") or tunnel<.98)
	env.volumetric_fog_density = .00138+.0021*tunnel+.0024*wet
	if course.district(s): env.volumetric_fog_density*=1.-.58*Track.window(s,34800.,35150.,39300.,39650.)
	env.ambient_light_energy = .32-.15*tunnel+.045*wet+flash*.36
	var night:=palette.y*(1.-wet)
	env.ambient_light_energy*=1.-night*.41
	var works=game.events.works
	key.light_energy*=1.-works.fade*.95-works.glow*.86+works.surge*.56
	env.ambient_light_energy*=1.-works.fade*.79-works.glow*.55
	var vision=game.events.horizons
	key.light_energy*=1.+.39*vision.weather-.8*vision.eclipse+.68*vision.pulse
	key.light_color=key.light_color.lerp(Color("ffce8b"),vision.weather).lerp(Color("ff3053"),vision.eclipse)
	env.ambient_light_energy*=1.+.54*vision.weather-.55*vision.eclipse
	env.volumetric_fog_density*=1.+.57*vision.weather-.48*vision.eclipse
	env.volumetric_fog_density*=1.-night*.43
	env.fog_density *= .78 if high else 1.
	surface_flash=0.
	count=0
	reflections=0
	_emitters(s,game.pilot)
	if course.district(s) and absf(s-36881.)<267.:
		var vessel:Transform3D=game.vistas.river.lifter.global_transform
		var arc:=1.-smoothstep(134.,267.,absf(s-36881.))
		_lamp(vessel,Vector3(7.,12.,11.),Color("ffd2bd"),arc*37.,30.,.14)
		_lamp(vessel,Vector3(-26.,-2.,14.),ICE,arc*17.,20.,.23)
		_lamp(vessel,Vector3(9.,-8.,6.),PINK,arc*15.,25.,.16)
	air.advance(game,s,time,wet,surface_flash)
	if low:
		env.ambient_light_energy*=1.19
	else:
		_bounce(s,road,wet,tunnel)
	if count<limit: _fixtures(s,road,wet)
	for i in range(count,active): lamps[i].hide()
	active=count
	road.asphalt.set_shader_parameter("mirror",sources)
	road.asphalt.set_shader_parameter("mirror_count",reflections)
	road.asphalt.set_shader_parameter("sun_axis",sun)
	road.asphalt.set_shader_parameter("pulse",time)
	for mat in finishes:
		mat.set_shader_parameter("sun_axis",sun)
		mat.set_shader_parameter("palette",palette)
		mat.set_shader_parameter("station",fposmod(s,50.))
		mat.set_shader_parameter("bore",tunnel)
		mat.set_shader_parameter("rain",wet)
		mat.set_shader_parameter("mint",surface_flash)
		mat.set_shader_parameter("forward_axis",-road.center.basis.z)
