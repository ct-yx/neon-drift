extends RefCounted
## Measure the real menu fly-through. Only the 3D buffer changes size.
const FPS := [0, 45, 60, 120]
const MANUAL_SCALES := [0., .70, .85, 1., 1.25]
const SCALES := [1.25, 1., .85, .70, .55]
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
var _quality := 1
var _key := ""
var _options := []
var _results := {}
var _scale_index := 0
var _samples: Array[float] = []
var _elapsed := 0.
var _warmup := .25
var _previous := 0
var _document: JavaScriptObject

func setup(view: Window) -> void:
	window = view
	_document = JavaScriptBridge.get_interface("document")
	window.size_changed.connect(_recalibrate)

func configure(new_fps: int, new_scale: int, quality: int) -> void:
	if fps_option == new_fps and scale_option == new_scale and _quality == quality: return
	fps_option = new_fps
	scale_option = new_scale
	_quality = quality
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
	var new_key := "v3-%dx%d-%d-%d-%d" % [window.size.x, window.size.y, refresh, fps_option, _quality]
	if _key == new_key: return
	_key = new_key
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
		if saved is Vector3i and _options.has(saved.x) and saved.y in range(SCALES.size()):
			target = saved.x
			measured = saved.z
			_apply_scale(SCALES[saved.y])
			return

	testing = true
	_rates.clear()
	_results.clear()
	_scale_index = 0
	_trial()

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
	var cache := ConfigFile.new()
	cache.load(PATH)
	cache.set_value("tests", _key, Vector3i(target,SCALES.find(scale),measured))
	if cache.save(PATH)==OK: preload("res://scripts/profile.gd").sync_web()
	print("WEB DISPLAY ", target, " FPS @ ", roundi(scale*100.), "% ", window.size)

func status() -> String:
	if testing: return "正在测试画质…  %d%%"%roundi(scale*100.)
	var label := "目标 %d FPS  ·  3D %d%%"%[target,roundi(scale*100.)]
	if measured>0: label += "  ·  测试 %d FPS"%measured
	return label
