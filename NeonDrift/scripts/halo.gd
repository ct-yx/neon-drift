extends RefCounted
# The master recording is the only clock. The two cue columns are followed
# by 128 logarithmic bands (full mix, musical bed, drums, held peaks).
const RATE := 40
const WIDTH := 130
var height := 0
var maps := {}
var chapter := -1
var active_song := &""
var enabled := not OS.get_cmdline_user_args().has("--plain")
var data: Image
var texture: ImageTexture
var targets: Array[ShaderMaterial] = []
var live := false
var response := Vector4.ZERO
var accent := Vector4.ZERO
var last_time := -1.
var motion_offset:=0.
var blending:=false

func bind(sky: Array[ShaderMaterial], road, river) -> void:
	targets.assign(sky)
	targets.append_array([road.asphalt,road.props.paint,road.deck_finish,river.material,river.inverted])
	for song in Audio.MUSIC:
		if Audio.sounds.has(song): load_map(song)
	print("HALO maps=",maps.size()," targets=",targets.size()," enabled=",enabled)

func load_map(song:StringName) -> bool:
	if maps.has(song): return true
	var bytes := FileAccess.get_file_as_bytes("res://assets/%s.halo"%song)
	var rows:=int(bytes.size()/(WIDTH*4))
	if rows<2 or bytes.size()!=WIDTH*rows*4:
		push_error("Missing or invalid music map %s"%song)
		return false
	var features:=Image.create_from_data(WIDTH,rows,false,Image.FORMAT_RGBA8,bytes)
	maps[song]=[features,ImageTexture.create_from_image(features)]
	return true

func _column(x:int,y:int) -> Vector4:
	var c := data.get_pixel(x,y)
	return Vector4(c.r,c.g,c.b,c.a)

func listen(city:int) -> void:
	var deck := Audio.decks[Audio.current]
	var song:StringName=deck.get_meta("sound",&"")
	var ready:bool=enabled and deck.playing and maps.has(song)
	if ready and (city!=chapter or song!=active_song):
		chapter=city
		active_song=song
		data=maps[song][0]
		texture=maps[song][1]
		height=data.get_height()
		last_time=-1.
		motion_offset=0.
		blending=false
		for mat in targets:
			mat.set_shader_parameter("halo_map",texture)
			mat.set_shader_parameter("halo_city",float(chapter))
			mat.set_shader_parameter("halo_duration",float(height)/RATE)
		print("HALO city=",city+1," song=",song," rows=",height)
	if live!=ready:
		live=ready
		response=Vector4.ZERO
		accent=Vector4.ZERO
		for mat in targets: mat.set_shader_parameter("halo_on",1. if live else 0.)
	if not live: return
	var time := Audio.audible_time()
	if time<last_time and time>last_time-.1: time=last_time
	last_time=time
	var f := clampf(time*RATE,0.,height-1.)
	var i := int(f)
	var j := mini(height-1,i+1)
	var hits := _column(0,i).lerp(_column(0,j),f-i)
	var cue := _column(1,i).lerp(_column(1,j),f-i)
	# Don't interpolate a travelling wave backwards through a new beat.
	if data.get_pixel(1,j).r < data.get_pixel(1,i).r: cue.x=data.get_pixel(1,i).r
	if data.get_pixel(1,j).a < data.get_pixel(1,i).a: cue.w=data.get_pixel(1,i).a
	# Keep orbital motion continuous while the two readings of the same
	# spectrum follow the squared gains of the music players.
	var rows:=Vector3((f+.5)/height,0.,0.)
	if Audio.rephrasing:
		var other:=1-Audio.current
		var old_time:=Audio.audible_time(Audio.decks[other])
		if not blending: motion_offset+=old_time-time
		var old_f:=clampf(old_time*RATE,0.,height-1.)
		var old_i:=int(old_f)
		var old_j:=mini(height-1,old_i+1)
		rows.y=(old_f+.5)/height
		rows.z=Audio.deck_gain[other]*Audio.deck_gain[other]
		hits=hits.lerp(_column(0,old_i).lerp(_column(0,old_j),old_f-old_i),rows.z)
		var old_cue:=_column(1,old_i)
		cue.y=lerpf(cue.y,old_cue.y,rows.z)
		cue.z=lerpf(cue.z,old_cue.z,rows.z)
		if rows.z>.5:
			cue.x=old_cue.x
			cue.w=old_cue.w
	blending=Audio.rephrasing
	response=hits
	accent=cue
	for mat in targets:
		mat.set_shader_parameter("halo_row",rows.x+motion_offset*RATE/height)
		mat.set_shader_parameter("halo_rows",rows)
		mat.set_shader_parameter("halo_hit",hits)
		mat.set_shader_parameter("halo_cue",cue)
