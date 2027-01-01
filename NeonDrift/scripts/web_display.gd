extends RefCounted
## Calibrate on the menu, then watch sustained load during a race.
const FPS := [0, 45, 60, 120]
const MANUAL_SCALES := [0., .70, .85, 1., 1.25]
const SCALES := [1.25, 1., .85, .70, .55, .45, .40]
const PATH := "user://web_display.cfg"

var window: Window
var fps_option := 0
var scale_option := 0
var refresh := 60
var target := 60
var scale := 1.
var testing := false
var measured := 0
var _rates := {}

var _active := false
var _quality := -1
var lighting
var _tier := 2 # low / medium / high
var _watch_time := 0.
var _frames := 0
var _slow_windows := 0
var _cooldown := 0.
var _last_frame := 0
var _key := ""
var _options := []
var _results := {}
var _scale_index := 0
var _samples: Array[float] = []
var _elapsed := 0.
var _warmup := .25
var _previous := 0
var _mobile := false
var _document: JavaScriptObject

func setup(view: Window, lights) -> void:
	lighting=lights
	window = view
	_mobile = bool(JavaScriptBridge.eval("window.neonIOS || /Android/.test(navigator.userAgent)"))
	if _mobile: window.scaling_3d_scale = .70
	_document = JavaScriptBridge.get_interface("document")
	window.size_changed.connect(_recalibrate)

func configure(new_fps: int, new_scale: int, quality: int) -> void:
	if fps_option == new_fps and scale_option == new_scale and _quality == quality: return
	fps_option = new_fps
	scale_option = new_scale
	_quality = quality
	_effects(_initial_tier())
	_key = ""
	_recalibrate()

func start() -> void:
	if _active: return
	_active = true
	_recalibrate()

func _recalibrate() -> void:
	if not _active: return
	var browser_rate = JavaScriptBridge.eval("window.neonDriftRefreshRate || 60")
	refresh = 120 if float(browser_rate) >= 112. else 60
	var new_key := "v5-" + "%dx%d-%d-%d-%d" % [window.size.x, window.size.y, refresh, fps_option, _quality]
	if _key == new_key: return
	_key = new_key
	_effects(_initial_tier())
	_slow_windows=0
	_last_frame=0
	_cooldown=1. if _mobile else 3.
	_options = [120, 60, 45] if refresh == 120 else [45]
	if fps_option != 0:
		_options.clear()
		_options.append(mini(FPS[fps_option], refresh))
	target = _options[0]
	measured = 0
	testing = false
	if scale_option != 0:
		_apply_scale(MANUAL_SCALES[scale_option])
		return

	var cache := ConfigFile.new()
	if cache.load(PATH) == OK and cache.has_section_key("tests", _key):
		var saved = cache.get_value("tests", _key)
		if saved is Vector4i and _options.has(saved.x) and saved.y in range(SCALES.size()):
			target = saved.x
			measured = saved.z
			_effects(saved.w)
			_apply_scale(SCALES[saved.y])
			return

	testing = true
	_rates.clear()
	_results.clear()
	# Avoid allocating a supersampled render target on high-DPI phones.
	_scale_index = 2 if _mobile else 0
	_trial()

func _initial_tier() -> int:
	if _quality==2: return 1 if _mobile else 2
	return 0 if _quality==3 else _quality+1

func _effects(tier:int) -> void:
	_tier=tier
	lighting.quality(tier==2,tier==0)

# Require two bad windows. Ignore isolated hitches, pauses and hidden tabs.
# Keep reductions for this session to avoid oscillating mid-corner.
func watch(racing:bool) -> void:
	if not racing or testing or (_quality!=2 and scale_option!=0) or _document.hidden:
		_last_frame=0
		_watch_time=0.
		_frames=0
		_slow_windows=0
		return
	var now:=Time.get_ticks_usec()
	var dt:=(now-_last_frame)*.000001
	_last_frame=now
	if dt>1. or dt<=0.: return
	if _cooldown>0.:
		_cooldown-=dt
		return
	_watch_time+=dt
	_frames+=1
	if _watch_time<1.5: return
	_slow_windows=_slow_windows+1 if _frames/_watch_time<target*.88 else 0
	_watch_time=0.
	_frames=0
	if _slow_windows<2: return
	_slow_windows=0
	_cooldown=1. if _mobile else 5.
	if _quality==2 and _tier>0:
		_effects(_tier-1)
	elif scale_option==0:
		var idx:=SCALES.find(scale)
		if idx<0 or idx+1>=SCALES.size(): return
		_apply_scale(SCALES[idx+1])
	else: return
	# Remember the real race load instead of restoring an optimistic menu result.
	if scale_option==0 and not _key.is_empty(): _save_result()

func _apply_scale(value: float) -> void:
	scale = value
	window.scaling_3d_scale = value

func _trial() -> void:
	_apply_scale(SCALES[_scale_index])
	_samples.clear()
	_elapsed = 0.
	_warmup = .25
	_previous = 0

func tick(sample_scene: bool) -> void:
	if not testing: return
	var now := Time.get_ticks_usec()
	var interval := (now-_previous)/1000000.
	var first := _previous == 0
	_previous = now
	if not sample_scene or _document.hidden or interval>.5:
		_warmup = .25
		_samples.clear()
		_elapsed = 0.
		return
	if first: return
	if _warmup > 0.:
		_warmup -= interval
		return
	_elapsed += interval
	_samples.append(interval)
	if _elapsed < .65: return

	_samples.sort()
	var fps := _samples.size()/_elapsed
	_rates[scale] = roundi(fps)
	var p90 := _samples[ceili(_samples.size()*.9)-1]
	for goal in _options:
		if not _results.has(goal) and fps >= (45. if goal==45 else goal*.94) and p90 <= 1.25/goal:
			_results[goal] = scale
	# Try lighter effects at native resolution before sacrificing sharpness.
	if _quality==2 and _tier>0 and scale<=1. and not _results.has(_options[0]):
		_effects(_tier-1)
		_results.clear()
		_trial()
		return
	_scale_index += 1
	if _results.has(_options[0]) or _scale_index == SCALES.size():
		_finish()
	else:
		_trial()

func _finish() -> void:
	target = _options.back()
	var selected: float = SCALES.back()
	for goal in _options:
		if _results.has(goal):
			target = goal
			selected = _results[goal]
			break
	measured = _rates[selected]
	_apply_scale(selected)
	testing = false
	_save_result()
	print("WEB DISPLAY ", target, " FPS @ ", roundi(scale*100.), "% ", window.size)

func _save_result() -> void:
	var cache := ConfigFile.new()
	cache.load(PATH)
	cache.set_value("tests", _key, Vector4i(target,SCALES.find(scale),measured,_tier))
	if cache.save(PATH)==OK: preload("res://scripts/profile.gd").sync_web()

func status() -> String:
	if testing: return "正在测试清晰度…  %d%%"%roundi(scale*100.)
	var label := "画质目标 %d FPS  ·  3D %d%%"%[target,roundi(scale*100.)]
	label += "  ·  特效"+str(["低","中","高"][_tier])
	if measured>0: label += "  ·  首测 %d FPS"%measured
	return label
