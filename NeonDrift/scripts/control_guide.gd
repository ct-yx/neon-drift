extends RefCounted
## Keep tutorial acknowledgement even if the player has not started a race.
const FILE := "user://control_guide.cfg"
const CONFIRM_RECT := Rect2(681,826,558,104)
const SCREEN := Vector2(1920,1080)
const CYAN := Color("64f6ff")
const MUTED := Color("c2c9e2")
var seen := ConfigFile.new()
var active := ""
var preview := Vector2.ZERO

func _init() -> void:
	seen.load(FILE)

func completed(profile) -> bool:
	# Profiles from older builds and legacy device guides count as returning.
	return profile.existing or seen.has_section("seen")

func present(c, replay:=false) -> bool:
	var game = c.game
	if active!="": return true
	if c.mode<0 or not game.check_id.is_empty() or game.observer or game.loading_stage: return false
	if game.phase not in [game.Phase.ATTRACT,game.Phase.RUNNING,game.Phase.COUNTDOWN,game.Phase.PAUSED]: return false
	if not replay and completed(game.profile): return false
	active = "touch" if c.touch else ("pad" if game.pad else "keyboard")
	c.release_all()
	game.ui.axis_latch = Vector2.ZERO
	c.visible = true
	c.queue_redraw()
	c.get_tree().paused = true
	return true

func handle(c,event:InputEvent) -> void:
	var confirm := false
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		confirm = event.pressed and CONFIRM_RECT.has_point(event.position*SCREEN/c.size)
	elif event is InputEventKey:
		confirm = event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_SPACE,KEY_ESCAPE]
	elif event is InputEventJoypadButton:
		confirm = event.pressed and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_START,JOY_BUTTON_B]
	if confirm:
		seen.set_value("seen",active,true)
		if seen.save(FILE)==OK: c.game.Profile.sync_web()
		close(c)

func close(c) -> void:
	active = ""
	c.get_tree().paused = false
	c._phase_changed(c.game.phase)

func _text(c,text:String,x:float,y:float,px:int,color:Color,centered:=false) -> void:
	var font:Font = c.game.ui.face
	if centered: x -= font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
	c.draw_string(font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func paint(c) -> void:
	var touch := active=="touch"
	var keyboard := active=="keyboard"
	var scale:Vector2 = c.size/SCREEN
	c.draw_set_transform(Vector2.ZERO,0.,scale)
	c.draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(.012,.01,.055,.9))
	var title := "触屏驾驶" if touch else ("PlayStation 手柄" if c.playstation else "Xbox 手柄")
	if keyboard: title = "键盘驾驶"
	_text(c,title,960,177,60,Color.WHITE,true)
	var sub := "横屏双手操作，左手转向，右手控制速度" if touch else "方向键选择，%s 确认，%s 返回"%[c.hint("A","ENTER"),c.hint("B","B")]
	if keyboard: sub = "方向键选择，回车确认，Esc 返回"
	_text(c,sub,960,242,30,MUTED,true)
	var names := ["转向","油门与氮气","刹车","暂停"]
	var notes := ["按住转向，双击同侧撞击","按住加速，上滑喷氮气","按住制动，松开滑行","点右上角暂停比赛"]
	var keys := ["左摇杆","RT  /  X","LT  /  B","START"]
	if keyboard:
		names[3] = "回溯与暂停"
		keys = ["A  /  D","W  /  SPACE","S","R  /  ESC"]
		notes = ["左右转向，双击同侧撞击","按住 W 加速，空格喷氮气","按住制动，松开滑行","R 回溯三秒，Esc 暂停"]
	elif not touch:
		notes = ["左右转向，配合 RB 侧撞","按住 RT 加速，点 X 喷氮气","按住 LT 或 B 制动","暂停或继续比赛"]
		if c.playstation:
			keys = ["左摇杆","R2  /  □","L2  /  ○","OPTIONS"]
			notes = ["左右转向，配合 R1 侧撞","按住 R2 加速，点 □ 喷氮气","按住 L2 或 ○ 制动","暂停或继续比赛"]
	for i in 4:
		var base := Vector2(225+751*(i%2),310+228*(i/2))
		c.draw_rect(Rect2(base,Vector2(719,204)),Color(.078,.089,.19,.92))
		c.draw_line(base,base+Vector2(718,0),Color(CYAN,.33),2.)
		var center := base+Vector2(143,102)
		if touch:
			preview = center
			match i:
				0:
					preview.x -= 59.
					c._steer(c.LEFT,-1.,false)
					preview.x += 118.
					c._steer(c.RIGHT,1.,false)
				1: c._gas(false)
				2: c._brake(false)
				3: c._pause_icon()
			preview = Vector2.ZERO
			c.draw_set_transform(Vector2.ZERO,0.,scale)
		else: _text(c,keys[i],center.x,center.y+13,37,CYAN,true)
		_text(c,names[i],base.x+278,base.y+85,38,Color.WHITE)
		_text(c,notes[i],base.x+278,base.y+143,28,MUTED)
	c.draw_rect(CONFIRM_RECT,CYAN)
	_text(c,"知道了" if touch else "%s   知道了"%c.hint("A","ENTER"),960,891,37,Color("090c25"),true)
	_text(c,"可在主菜单的「操作说明」中再次查看键位",960,985,25,MUTED,true)
