extends RefCounted
## All paths stay relative to this Godot user's data directory, including in CI.
const OPTIONS := ["master","music","sfx","shake","fullscreen","quality","voice","target_fps","resolution","controls","difficulty","show_fps"]
const OPTION_MAX := {"shake":2,"quality":1,"target_fps":3,"resolution":4,"controls":3,"difficulty":2,"show_fps":1}
const DEFAULTS := {"master":85,"music":70,"sfx":85,"shake":2,"fullscreen":false,"quality":1,"voice":true,"target_fps":0,"resolution":0,"controls":0,"difficulty":1,"show_fps":0}
const PATH:="user://night_profile.json"
var path:=PATH
var existing := false
var session_only:=false
const VOICE_LIMIT := 5
var voice_tries := 0
var listening_date: Dictionary = {}
var missed_dawn := preload("res://scripts/missed_dawn.gd").new()
var previous_run := {}
var journey := {}

func resume_race() -> int:
	return int(journey.get("race",-1))

static func sync_web() -> void:
	# The Web template mounts user:// on IndexedDB. Request a flush after
	# committing the final file name, instead of relying on a page exit event.
	if OS.has_feature("web") and OS.is_userfs_persistent():
		JavaScriptBridge.force_fs_sync()

var drive_lines := {}
var outer_draws := {}
var outer_takes := {}

var settings := DEFAULTS.duplicate()
var high := 0
var farthest := 0.
var longest := 0.
var runs := 0
var save_ok := true
var unlocked := 1
var unlocked_races := 1
var records := [{},{},{},{},{}]
var link_records := [{},{},{},{}]
var cleared := false
var story_best := 0
var story_fastest := 0.
# The 9.85 and 26.05 km leaderboards still count toward unlocks. Both
# precede the new district and the two playable breaks in the boss fight.
var long_records:=[{},{},{},{},{}]
var long_links:=[{},{},{},{}]
var long_best:=0
var long_time:=0.
var sprint_records := [{},{},{},{},{}]
var sprint_best := 0
var sprint_time := 0.
var city_best := 0
var city_time := 0.
var four_chapter_best := 0
var four_chapter_time := 0.

func complete(index:int,points:int,seconds:float,peak_kmh:=0,rank:=0,link:=false) -> void:
	var table := link_records if link else records
	if index<0 or index>=table.size() or (index>=unlocked and index!=4): return
	unlocked_races = maxi(unlocked_races,mini(9,index*2+int(link)+2))
	var best:Dictionary = table[index]
	best.points = maxi(best.get("points",0),points)
	best.time = minf(best.get("time",seconds),seconds)
	if peak_kmh>0: best.peak_kmh = maxi(best.get("peak_kmh",0),peak_kmh)
	if rank>0 and rank<=6: best.rank = mini(best.get("rank",rank),rank)
	if not link:
		if index==4: cleared = true
		unlocked = mini(records.size(),maxi(index+2,unlocked))
	save()

func finish_story(points: int, seconds: float) -> void:
	story_best = maxi(points,story_best)
	story_fastest = seconds if story_fastest<=0. else minf(story_fastest,seconds)
	save()

func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file): return {}
	var decoder := JSON.new()
	if decoder.parse(FileAccess.get_file_as_string(file))!=OK: return {}
	var content = decoder.data
	if content is Dictionary and content.get("version")==1:
		return content
	return {}

func _number(data: Dictionary, key: String, fallback: float, limit: float) -> float:
	var v = data.get(key)
	if (v is float or v is int) and is_finite(v) and v>=0 and v<=limit:
		return v
	return fallback

func load_data() -> void:
	var data := _read(path)
	if data.is_empty(): data = _read(path+".bak")
	# Carry unlocks and settings forward exactly once. Older executables
	# discard unrecognised record tables when they save their own profile.
	if path==PATH and data.is_empty():
		data=_read("user://profile.json")
		if data.is_empty():data=_read("user://profile.json.bak")
	existing = not data.is_empty()
	listening_date = preload("res://scripts/encore.gd").read(data.get("listening_date"))
	high = int(_number(data,"high_score",0.,9e15))
	farthest = _number(data,"best_distance",0.,1e13)
	longest = _number(data,"longest_time",0.,1e12)
	runs = int(_number(data,"runs",0.,1e9))
	records = [{},{},{},{},{}]
	unlocked = 1
	story_best = int(_number(data,"story_best",0.,9e15))
	story_fastest = _number(data,"story_time",0.,1e12)
	# The four-chapter prologue and the full journey have different finish lines.
	if data.has("cleared"):
		four_chapter_best = int(_number(data,"four_chapter_best",0.,9e15))
		four_chapter_time = _number(data,"four_chapter_time",0.,1e12)
	else:
		four_chapter_best = story_best
		four_chapter_time = story_fastest
		story_best = 0
		story_fastest = 0.
	# Keep shorter five-city records separate from full express journeys.
	city_best = story_best
	city_time = story_fastest
	sprint_best = int(_number(data,"express_best",0.,9e15))
	sprint_time = _number(data,"express_time",0.,1e12)
	long_best = int(_number(data,"long_best",0.,9e15))
	long_time = _number(data,"long_time",0.,1e12)
	story_best = int(_number(data,"night_best",0.,9e15))
	story_fastest = _number(data,"night_time",0.,1e12)
	cleared = false
	sprint_records = [{},{},{},{},{}]
	_read_chapters(data.get("chapters"),sprint_records,data.get("cleared")==true)
	long_records=[{},{},{},{},{}]
	_read_chapters(data.get("long_chapters"),long_records,data.get("cleared")==true)
	_read_chapters(data.get("night_chapters"),records,data.get("cleared")==true)
	long_links=_read_links(data.get("long_links"))
	link_records=_read_links(data.get("night_links"))
	# Before individual races were selectable, every open city was a valid start.
	var legacy:=unlocked*2-1
	unlocked_races=clampi(int(_number(data,"unlocked_races",legacy,9.)),1,9)
	for i in link_records.size():
		if not link_records[i].is_empty(): unlocked_races=maxi(unlocked_races,i*2+3)
	if cleared: unlocked_races=9
	unlocked=maxi(unlocked,(unlocked_races+1)/2)
	journey = {}
	var saved = data.get("journey")
	if saved is Dictionary and saved.get("rows") is Array and saved.get("places") is Array:
		var race := int(_number(saved,"race",-1,8))
		if race>=0 and race<unlocked_races and saved.rows.size()<=4 and saved.places.size()<=8:
			journey = saved
	missed_dawn.read(data.get("missed_dawn") if cleared else null)
	previous_run = preload("res://scripts/last_trip.gd").read(data.get("previous_run")) if cleared else {}
	outer_draws.clear()
	var draws=data.get("outer_draws")
	if draws is Dictionary:
		var pools:=preload("res://scripts/outer_radio.gd").POOLS
		for i in pools.size():
			var ids=draws.get(str(i))
			if not ids is Array or ids.size()>pools[i].size(): continue
			var valid:Array[int]=[]
			for id in ids:
				# JSON returns numbers as floats. Godot Array.has compares types.
				if not (id is float or id is int) or not is_finite(id) or id<0 or id>=pools.size() or id!=int(id): continue
				if int(id) in pools[i] and int(id) not in valid: valid.append(int(id))
			if not valid.is_empty(): outer_draws[str(i)]=valid
	outer_takes.clear()
	var takes=data.get("outer_takes")
	if takes is Dictionary:
		for key in takes:
			var id=takes[key]
			if not id is String or not Audio.TOWER.has(StringName(id)): continue
			var base:String=key.get_slice("/",1) if "/" in key else key
			if not ("miles_" in base or "crew_" in base or base.ends_with("_leads") or base.ends_with("_chases")) or not Audio.TOWER.has(StringName(base)): continue
			if key!=base and (key.length()!=base.length()+2 or not key.left(1) in "01234567"): continue
			if id==base or id.begins_with(base+"_") or ("crew_" in base and "crew_" in id):
				outer_takes[key]=id
	drive_lines.clear()
	if data.get("drive_lines") is Array:
		for id in data.drive_lines:
			if id is String and id.begins_with("riff_") and Audio.TOWER.has(StringName(id)):
				drive_lines[StringName(id)]=true
	settings = DEFAULTS.duplicate()
	var options = data.get("settings")
	if options is Dictionary:
		for key in OPTIONS:
			if key in ["fullscreen","voice"]:
				if options.get(key) is bool: settings[key] = options[key]
			else:
				settings[key] = int(_number(options,key,DEFAULTS[key],OPTION_MAX.get(key,100)))

	# A player who already won the three-round version keeps normal controls.
	voice_tries = int(_number(data,"voice_rounds",_number(data,"voice_tries",0.,3.),VOICE_LIMIT))
	if not settings.voice or (not data.has("voice_rounds") and voice_tries==3):
		voice_tries = VOICE_LIMIT

func _read_record(value:Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var t := _number(value,"time",0.,1e12)
	var points := int(_number(value,"points",0.,9e15))
	if t<=0. or points<=0: return {}
	var best := {"points":points,"time":t}
	var peak := _number(value,"peak_kmh",0.,10000.)
	var rank := _number(value,"rank",0.,6.)
	if peak>0. and peak==int(peak): best.peak_kmh=int(peak)
	if rank>0. and rank==int(rank): best.rank=int(rank)
	return best

func _read_links(links) -> Array:
	var target:=[{},{},{},{}]
	if links is Array:
		for i in mini(links.size(),target.size()): target[i]=_read_record(links[i])
	return target

func _read_chapters(chapters, target:Array, won:bool) -> void:
	if not chapters is Array: return
	for i in mini(target.size(),chapters.size()):
		if not chapters[i] is Dictionary: break
		var best := _read_record(chapters[i])
		if best.is_empty(): continue
		if i==4 and won: cleared = true
		elif i>=unlocked: continue
		target[i] = best
		unlocked = maxi(unlocked,mini(i+2,target.size()))

func save() -> bool:
	if session_only:return true
	save_ok = false
	var tmp := path+".tmp"
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if not f: return false
	f.store_string(JSON.stringify({"version":1,"journey":journey,"high_score":high,"best_distance":farthest,
		"longest_time":longest,"runs":runs,"settings":settings,"voice_rounds":voice_tries,"chapters":sprint_records,
		"long_chapters":long_records,"long_links":long_links,"long_best":long_best,"long_time":long_time,
		"unlocked_races":unlocked_races,"night_chapters":records,"night_links":link_records,"night_best":story_best,"night_time":story_fastest,
		"listening_date":listening_date,"missed_dawn":missed_dawn.data(),
		"previous_run":previous_run,"drive_lines":drive_lines.keys(),"outer_draws":outer_draws,"outer_takes":outer_takes,
		"four_chapter_best":four_chapter_best,"four_chapter_time":four_chapter_time,
		"cleared":cleared,"story_best":city_best,"story_time":city_time,
		"express_best":sprint_best,"express_time":sprint_time},"  ",true,true))
	f.flush()
	var error := f.get_error()
	f.close()
	if error!=OK or _read(tmp).is_empty(): return false
	var base := ProjectSettings.globalize_path(path)
	# Keep the previous readable generation even if the primary was truncated.
	if not _read(path).is_empty():
		if DirAccess.copy_absolute(base,base+".bak")!=OK: return false
	save_ok = DirAccess.rename_absolute(base+".tmp",base)==OK
	if save_ok: sync_web()
	return save_ok

func finish(points: int, meters: float, seconds: float) -> bool:
	var record := points>high
	high = maxi(high,points)
	farthest = maxf(farthest,meters)
	longest = maxf(longest,seconds)
	runs += 1
	save()
	return record
