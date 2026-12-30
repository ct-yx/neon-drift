extends Control
## Touch, mouse and gamepad share the same driving actions and menu handlers.
const SCREEN := Vector2(1920, 1080)
const LEFT := Rect2(58, 772, 213, 196)
const RIGHT := Rect2(278, 772, 213, 196)
const BRAKE := Rect2(1410, 792, 193, 176)
const GAS := Rect2(1614, 682, 248, 286)
const PAUSE := Rect2(1690, 125, 166, 135)
const TOUCH_KEYS := ["按住油门", "按住刹车", "左右方向键", "转弯时自动", "油门上滑", "双击同向", "右上角 / 设置", "结算时点重来"]
const PS_KEYS := ["R2  /  ×", "L2  /  ○", "左摇杆  /  十字键", "转弯时自动", "点按 □", "方向 + R1", "OPTIONS / SHARE", "×   ·   选中重试"]
const PS_BUTTONS := {"A":"×", "B":"○", "X":"□", "Y":"△", "START":"OPTIONS"}
const DARK := Color(.032, .023, .11, .64)
const CYAN := Color("58f7ff")
const PINK := Color("ff578e")
var game
var touch := false
var playstation := false
var mode := -1
var _mobile := false
var _pad_id := -1
var _fingers := {}
var _gas_start := 0.
var _boosting := false
var _menu_finger := -1

func setup(run) -> void:
	game = run
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.emulate_mouse_from_touch = false
	_mobile = DisplayServer.is_touchscreen_available()
	if OS.has_feature("web"):
		_mobile = JavaScriptBridge.eval("/Android|iPhone|iPad|Mobile/i.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)")
	touch = _mobile
	var pads := Input.get_connected_joypads()
	if not pads.is_empty(): _use_pad(pads[0])
	Input.joy_connection_changed.connect(_connection_changed)
	get_window().focus_exited.connect(_lost_focus)
	get_window().size_changed.connect(release_all)
	game.phase_changed.connect(_phase_changed)
	_phase_changed(game.phase)

func hint(button: String, keyboard: String) -> String:
	if touch: return ""
	if not game.pad: return keyboard
	return PS_BUTTONS.get(button, button) if playstation else button

func _use_pad(device: int) -> void:
	if device == _pad_id and game.pad: return
	release_all()
	_pad_id = device
	var model := Input.get_joy_name(device).to_lower()
	if OS.has_feature("web"):
		# Some browsers report only "Standard Gamepad" to the engine.
		model += str(JavaScriptBridge.eval("navigator.getGamepads?.()[%d]?.id || ''" % device)).to_lower()
	playstation = "dualshock" in model or "dualsense" in model or "playstation" in model or "054c" in model or "sony" in model
	_select(false, true)

func configure(value: int) -> void:
	if mode == value: return
	mode = value
	var pads := Input.get_connected_joypads()
	if mode in [0,3] and not pads.is_empty():
		_pad_id = -1
		_use_pad(pads[0])
	else: _select(_mobile,false)

func _select(is_touch: bool, pad: bool) -> void:
	if mode>0:
		is_touch = mode==2
		pad = mode==3
	if touch == is_touch and game.pad == pad: return
	if not is_touch: release_all()
	touch = is_touch
	game.pad = pad
	game.ui.axis_latch = Vector2.ZERO
	game.ui.queue_redraw()
	queue_redraw()

func _connection_changed(device: int, connected: bool) -> void:
	if connected or device != _pad_id: return
	_pad_id = -1
	if game.pad:
		_lost_focus()
		_select(_mobile, false)

func _lost_focus() -> void:
	release_all()
	game.ui.axis_latch = Vector2.ZERO
	game.ui.gallery.latched = false
	if game.phase == game.Phase.RUNNING and not game.demo and not game.observer and game.check_id.is_empty():
		game.pause_run()

func _phase_changed(phase: int) -> void:
	_menu_finger = -1
	if phase not in [game.Phase.COUNTDOWN, game.Phase.RUNNING]: release_all()
	visible = not game.demo and phase in [game.Phase.COUNTDOWN, game.Phase.RUNNING, game.Phase.ENDING]
	queue_redraw()

func release_all() -> void:
	for action in _fingers.values(): Input.action_release(action)
	if _boosting: Input.action_release("thrust")
	_fingers.clear()
	_boosting = false
	_menu_finger = -1
	game.ui.drag = -1
	queue_redraw()

func handle(event: InputEvent) -> bool:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_select(true, false)
		if visible:
			_drive_touch(event)
		else:
			_menu_touch(event)
		return true
	if event is InputEventJoypadButton and event.pressed:
		_use_pad(event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > .45:
		_use_pad(event.device)
	elif event is InputEventMouseMotion and (not _fingers.is_empty() or _menu_finger>=0):
		# Web can emit mouse motion just before the matching touch drag.
		return true
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and not touch and event.relative.length() > 2.):
		_select(false, false)
	return false

func _menu_touch(event: InputEvent) -> void:
	# Forward just the first finger, including slider drags, to the menu.
	if event is InputEventScreenTouch:
		if event.pressed and _menu_finger == -1: _menu_finger = event.index
		if _menu_finger != event.index: return
		var click := InputEventMouseButton.new()
		click.position = event.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = event.pressed and not event.canceled
		if not click.pressed: _menu_finger = -1
		game.route_input(click)
	elif event.index == _menu_finger:
		var drag := InputEventMouseMotion.new()
		drag.position = event.position
		drag.relative = event.relative
		game.route_input(drag)

func _action(action: StringName, pressed: bool) -> void:
	if pressed: Input.action_press(action)
	else: Input.action_release(action)
	# action_press changes polling state only. Also deliver the tap to the
	# existing launch, nitro and radio handlers between physics ticks.
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	game.route_input(event)

func _drive_touch(event: InputEvent) -> void:
	var point: Vector2 = event.position * SCREEN / size.max(Vector2.ONE)
	var finger: int = event.index
	var action: StringName = _fingers.get(finger, &"")
	if event is InputEventScreenDrag:
		if action == &"gas":
			var lift := _gas_start - point.y
			if not _boosting and lift > 82.:
				_boosting = true
				_action(&"thrust", true)
			elif _boosting and lift < 32.:
				_boosting = false
				_action(&"thrust", false)
		elif action in [&"left_bank", &"right_bank"]:
			var next := action
			if LEFT.has_point(point): next = &"left_bank"
			if RIGHT.has_point(point): next = &"right_bank"
			if next != action and not _fingers.values().has(next):
				_action(action, false)
				_fingers[finger] = next
				_action(next, true)
	elif not event.pressed or event.canceled:
		if action == &"": return
		_fingers.erase(finger)
		if action == &"gas" and _boosting:
			_boosting = false
			_action(&"thrust", false)
		_action(action, false)
	else:
		if PAUSE.has_point(point) and game.phase == game.Phase.RUNNING:
			game.pause_run()
			return
		if LEFT.has_point(point): action = &"left_bank"
		elif RIGHT.has_point(point): action = &"right_bank"
		elif GAS.has_point(point): action = &"gas"
		elif BRAKE.has_point(point): action = &"brake"
		elif game.phase == game.Phase.ENDING or game.boss():
			_menu_touch(event)
			return
		if action == &"" or _fingers.values().has(action): return
		_fingers[finger] = action
		if action == &"gas": _gas_start = point.y
		if action in [&"left_bank", &"right_bank"] and game.phase == game.Phase.RUNNING:
			game.tap_direction(-1. if action == &"left_bank" else 1.)
		_action(action, true)
	queue_redraw()

# Thin luminous edges retain road visibility. The rectangular hit zones stay generous.
func _dial(center:Vector2, radius:float, color:Color, down:bool) -> void:
	draw_circle(center,radius,Color(.025,.041,.12,.4),true,-1.,true)
	draw_circle(center,radius,Color(color,.25 if down else .055),true,-1.,true)
	draw_arc(center,radius-6.,0.,TAU,72,Color(color,.31),1.6,true)
	for sign_y in [-1,1]:
		var a:float = sign_y*PI*.5
		if down:
			for width in [24.,13.,7.]:
				draw_arc(center,radius,a-1.37,a+1.37,40,Color(color,.14),width,true)
		draw_arc(center,radius,a-1.2,a+1.2,40,Color(color,1. if down else .73),4. if down else 2.5,true)
		for j in [-1,0,1]:
			var v := Vector2.from_angle(a+j*.105)
			draw_line(center+v*(radius-13.),center+v*(radius-6.),Color(color,.8),2.,true)

func _chevron(center:Vector2, forward:Vector2, length:float, ink:Color, width:float) -> void:
	var wing := forward.orthogonal()*length
	var tail := center-forward*length*.38
	var points := PackedVector2Array([tail-wing,center+forward*length*.38,tail+wing])
	draw_polyline(points,Color(ink,.14),width+9.,true)
	draw_polyline(points,ink,width,true)

func _label(text: String, center: Vector2, px: int, ink: Color) -> void:
	draw_string(game.ui.face, center + Vector2(-125, px * .35), text, HORIZONTAL_ALIGNMENT_CENTER, 250, px, ink)

func _draw() -> void:
	if not touch: return
	draw_set_transform(Vector2.ZERO, 0., size / SCREEN)
	var held := _fingers.values()
	for side in [-1, 1]:
		var pos := (LEFT if side<0 else RIGHT).get_center()
		var down := held.has(&"left_bank" if side<0 else &"right_bank")
		_dial(pos,85.,CYAN,down)
		_chevron(pos,Vector2(side,0),32.,Color.WHITE if down else Color("bcfcff"),10.)
	var brake := BRAKE.get_center()
	_dial(brake,77.,PINK,held.has(&"brake"))
	_label("刹车",brake,36,Color("ffd2e2"))
	var gas := GAS.get_center()
	var tone := Color("78ffb9") if _boosting else CYAN
	_dial(gas,111.,tone,held.has(&"gas"))
	for i in 2:
		_chevron(gas+Vector2(0,-65+i*19),Vector2.UP,24.,Color(tone,1. if i else .53),5.)
	_label("上滑氮气",gas+Vector2(0,-10),27,tone)
	_label("油门",gas+Vector2(0,40),42,Color.WHITE)
	if game.phase == game.Phase.RUNNING:
		var pause := PAUSE.get_center()
		_dial(pause,53.,CYAN,false)
		for x in [-12,12]:
			draw_line(pause+Vector2(x,-17),pause+Vector2(x,17),Color.WHITE,8.,true)
