extends Control
## Touch, mouse and gamepad share the same driving actions and menu handlers.
var safe := Vector4.ZERO
const SCREEN := Vector2(1920, 1080)
const LEFT := Rect2(58, 772, 213, 196)
const RIGHT := Rect2(278, 772, 213, 196)
const BRAKE := Rect2(1410, 792, 193, 176)
const GAS := Rect2(1614, 682, 248, 286)
const PAUSE := Rect2(1690, 125, 166, 135)
const TOUCH_KEYS := ["按住油门", "按住刹车", "左右方向键", "转弯时自动", "油门上滑", "双击同向", "右上角 / 设置", "结算时点重来"]
const PS_KEYS := ["R2  /  ×", "L2  /  ○", "左摇杆  /  十字键", "转弯时自动", "点按 □", "方向 + R1", "OPTIONS / 设置", "×   ·   选中重试"]
const PS_BUTTONS := {"A":"×", "B":"○", "X":"□", "Y":"△", "START":"OPTIONS"}
const VIOLET := Color("bd70ff")
const CYAN := Color("58f7ff")
const PINK := Color("ff578e")
var game
var guide := preload("res://scripts/control_guide.gd").new()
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
	process_mode = PROCESS_MODE_ALWAYS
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
	if guide.active=="pad": guide.close(self)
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
	visible = guide.active!="" or (not game.demo and phase in [game.Phase.COUNTDOWN, game.Phase.RUNNING, game.Phase.ENDING])
	queue_redraw()

func release_all() -> void:
	for action in _fingers.values(): Input.action_release(action)
	if _boosting: Input.action_release("thrust")
	_fingers.clear()
	_boosting = false
	_menu_finger = -1
	game.ui.drag = -1
	queue_redraw()

func _input(event:InputEvent) -> void:
	if guide.active!="":
		get_viewport().set_input_as_handled()
		guide.handle(self,event)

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
	var point: Vector2 = event.position
	point.x -= safe.x if point.x<size.x*.5 else size.x-SCREEN.x-safe.z
	point.y -= safe.y if point.y<540. else -safe.w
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

# Local artwork coordinates are independent of the rectangular touch targets.
func _at(rect:Rect2, mirror:=1.) -> void:
	var scale := Vector2.ONE
	var center := rect.get_center() if guide.preview==Vector2.ZERO else guide.preview
	if guide.preview==Vector2.ZERO:
		center.x += safe.x if center.x<960. else size.x-SCREEN.x-safe.z
		center.y += safe.y if center.y<540. else -safe.w
	else: center.x+=(size.x-SCREEN.x)*.5
	var zoom := 1. if guide.preview==Vector2.ZERO else .56
	draw_set_transform(center*scale,0.,scale*Vector2(mirror,1.)*zoom)

func _light(a:Vector2,b:Vector2,tint:Color,width:=3.) -> void:
	draw_line(a,b,Color(tint,.09),width+15.,true)
	draw_line(a,b,Color(tint,.24),width+6.,true)
	draw_line(a,b,tint,width,true)
	draw_line(a,b,Color(Color.WHITE,.84),1.4,true)

func _glass(shape:PackedVector2Array,tint:Color,pressed:bool) -> void:
	var colors := PackedColorArray()
	var inset := PackedVector2Array()
	for p in shape:
		var light := clampf(.12-p.y*.0009+(.26 if pressed else 0.),.03,.55)
		colors.append(Color(Color("04091b").lerp(tint,light),.84 if pressed else .69))
		inset.append(p*.91)
	draw_polygon(shape,colors)
	shape.append(shape[0])
	inset.append(inset[0])
	if pressed: draw_polyline(shape,Color(tint,.23),15.,true)
	draw_polyline(shape,Color(tint,.15),7.,true)
	draw_polyline(shape,tint,2.3,true)
	draw_polyline(inset,Color(tint,.4),1.4,true)

func _slash(p:Vector2,ink:Color) -> void:
	draw_colored_polygon(PackedVector2Array([p,p+Vector2(10,-2),p+Vector2(22,-14),p+Vector2(12,-12)]),ink)

func _steer(rect:Rect2,side:float,down:bool) -> void:
	_at(rect,-side)
	_glass(PackedVector2Array([Vector2(-104,8),Vector2(-58,-53),Vector2(94,-86),
		Vector2(38,-5),Vector2(78,76),Vector2(-55,62)]),CYAN,down)
	_light(Vector2(-94,-4),Vector2(-58,-53),CYAN)
	_light(Vector2(-58,-53),Vector2(21,-70),CYAN)
	_light(Vector2(-35,64),Vector2(66,75),CYAN)
	for i in 3: _slash(Vector2(20+i*18,-73-i*4),CYAN)
	for i in 2:
		var c := Vector2(-18+i*28-(7 if down else 0),0)
		var ink := Color.WHITE if i==0 else CYAN
		var arrow := PackedVector2Array([c+Vector2(8,-33),c+Vector2(27,-33),c+Vector2(-4,0),
			c+Vector2(27,33),c+Vector2(8,33),c+Vector2(-24,0)])
		draw_polyline(arrow,Color(CYAN,.2),10.,true)
		draw_colored_polygon(arrow,ink)
		arrow.append(arrow[0])
		draw_polyline(arrow,ink,1.4,true)

func _brake(down:bool) -> void:
	_at(BRAKE)
	_glass(PackedVector2Array([Vector2(-88,69),Vector2(-49,-51),Vector2(15,-51),
		Vector2(34,-64),Vector2(81,-64),Vector2(89,-54),Vector2(72,2),Vector2(76,25),
		Vector2(29,69)]),PINK,down)
	_light(Vector2(-60,-16),Vector2(-49,-51),PINK,6.)
	_light(Vector2(-49,-51),Vector2(-21,-51),PINK)
	for i in 3: _slash(Vector2(1+i*13,65),PINK)
	var hub := Vector2(3,5)
	draw_circle(hub,42.,Color(PINK,.22))
	draw_arc(hub,31.,0.,TAU,48,Color("fff1fb"),14.,true)
	draw_circle(hub,12.,Color.WHITE,true,-1.,true)
	for i in 8: draw_circle(hub+Vector2.from_angle(i*PI/4.)*31.,3.5,Color("a11856"),true,-1.,true)
	for angle in [0.,PI]:
		draw_arc(hub,41. if down else 47.,angle-.68,angle+.68,20,Color("ffcae9"),8.,true)

func _gas(down:bool) -> void:
	_at(GAS)
	var tone := VIOLET if _boosting else CYAN
	_glass(PackedVector2Array([Vector2(0,-132),Vector2(81,-94),Vector2(119,67),
		Vector2(82,130),Vector2(51,115),Vector2(-51,115),Vector2(-82,130),
		Vector2(-119,67),Vector2(-81,-94)]),tone,down)
	var phase := fmod(Time.get_ticks_msec()/540.,1.) if down else 0.
	for side in [-1.,1.]:
		_light(Vector2(40*side,-113),Vector2(81*side,-94),tone)
		_light(Vector2(81*side,-94),Vector2(91*side,-52),tone)
		_light(Vector2(119*side,67),Vector2(82*side,130),tone)
		for j in 7:
			var p := Vector2((105-j*4)*side,55-j*17)
			var lit := j<3 or (down and j<=phase*8.) or _boosting
			draw_colored_polygon(PackedVector2Array([p,p+Vector2(-11*side,-7),p+Vector2(-14*side,-19),p+Vector2(-3*side,-12)]),Color(tone,1. if lit else .32))
	for i in 3:
		var color:Color = [VIOLET,Color("4c9bff"),CYAN][i]
		var pulse := .5-.5*cos(phase*TAU) if down else 0.
		var y := -91.+i*45.-pulse*9.
		var chevron := PackedVector2Array([Vector2(-54,y+38),Vector2(0,y),Vector2(54,y+38),
			Vector2(54,y+55),Vector2(0,y+19),Vector2(-54,y+55)])
		var highlight := color.lightened(.48+pulse*.26)
		draw_polyline(chevron,Color(color,.12),21.,true)
		draw_polyline(chevron,Color(color,.32),8.,true)
		draw_polygon(chevron,PackedColorArray([color,highlight,color,color.darkened(.22),color,color.darkened(.22)]))
		draw_polyline(chevron.slice(0,3),Color.WHITE,2.8 if down else 1.6,true)
		var tip := Vector2((i-1)*29,59)
		var length := (38. if i==1 else 25.)+(20. if _boosting else 0.)
		draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(4,7),tip+Vector2(0,length),tip+Vector2(-4,7)]),tone)

func _process(_delta:float) -> void:
	if visible and touch and _fingers.find_key(&"gas")!=null: queue_redraw()

func _pause_icon() -> void:
	_at(PAUSE)
	_glass(PackedVector2Array([Vector2(-67,45),Vector2(-28,-45),Vector2(67,-45),Vector2(28,45)]),CYAN,false)
	_light(Vector2(-66,45),Vector2(-38,-22),CYAN)
	for i in 3: _slash(Vector2(-33+i*14,-38),CYAN)
	for x in [-12,12]: draw_line(Vector2(x,-18),Vector2(x,18),Color.WHITE,10.,true)

func _draw() -> void:
	if guide.active!="":
		guide.paint(self)
		return
	if not touch: return
	var held := _fingers.values()
	_steer(LEFT,-1.,held.has(&"left_bank"))
	_steer(RIGHT,1.,held.has(&"right_bank"))
	_brake(held.has(&"brake"))
	_gas(held.has(&"gas"))
	if game.phase==game.Phase.RUNNING: _pause_icon()
