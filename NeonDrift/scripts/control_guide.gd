extends RefCounted
## Keep tutorial acknowledgement even if the player has not started a race.
const FILE := "user://control_guide.cfg"
const CONFIRM_RECT := Rect2(162,773,472,97)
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
		confirm = event.pressed and CONFIRM_RECT.has_point(event.position-(c.size-SCREEN)*.5)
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

func _plate(c,rect:Rect2,color:Color,cut:=12.) -> void:
	var a:=rect.position
	var b:=rect.end
	c.draw_colored_polygon(PackedVector2Array([a+Vector2(cut,0),Vector2(b.x,a.y),b-Vector2(cut,0),Vector2(a.x,b.y)]),color)

func _keys(c,labels:String,center:Vector2,tint:Color) -> void:
	var parts:=labels.split("  /  ")
	var widths: Array[float]=[]
	var total:float=-14.
	for label in parts:
		var w:=maxf(76.,c.game.ui.lean.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x+42.)
		widths.append(w)
		total+=w+14.
	var x:=center.x-total*.5
	for i in parts.size():
		var key:=Rect2(x,center.y-37.,widths[i],68.)
		_plate(c,Rect2(key.position,key.size+Vector2(0,6)),Color(tint,.54))
		_plate(c,key,tint)
		_plate(c,key.grow(-2),Color("141739"))
		var pos:=Vector2(x+19.,center.y+9.)
		c.draw_string(c.game.ui.lean,pos,parts[i],HORIZONTAL_ALIGNMENT_CENTER,widths[i]-38.,29,Color.WHITE)
		x+=widths[i]+14.

func paint(c) -> void:
	var touch := active=="touch"
	var keyboard := active=="keyboard"
	var scale:=Vector2.ONE
	c.draw_rect(Rect2(Vector2.ZERO,c.size),Color("080923"))
	c.draw_set_transform((c.size-SCREEN)*.5,0.,scale)
	c.draw_texture_rect(c.game.ui.backdrop,Rect2(Vector2.ZERO,SCREEN),false)
	c.draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(.02,.015,.105,.58))
	_plate(c,Rect2(682,-8,1440,1096),Color("080923e8"),205.)
	_plate(c,Rect2(696,-8,208,1096),Color(CYAN,.32),205.)
	var pink:=Color("ff357e")
	var title := "触屏驾驶" if touch else ("PlayStation" if c.playstation else "Xbox 手柄")
	if keyboard: title = "键盘驾驶"
	var tag := "TOUCH" if touch else ("KEYBOARD" if keyboard else "GAMEPAD")
	for i in 3: _plate(c,Rect2(163+i*24,200,28,30),pink if i==2 else CYAN,11.)
	c.draw_string(c.game.ui.lean,Vector2(253,226),"DRIVE   /   "+tag,HORIZONTAL_ALIGNMENT_LEFT,-1,31,CYAN)
	c.draw_string(c.game.ui.display,Vector2(144,362),title,HORIZONTAL_ALIGNMENT_LEFT,-1,88,Color.WHITE)
	var sub := "横屏双手操作，左手转向，右手控制速度" if touch else "方向键选择，%s 确认，%s 返回"%[c.hint("A","ENTER"),c.hint("B","B")]
	if keyboard: sub = "方向键选择，回车确认，Esc 返回"
	_text(c,sub,166,433,28,Color.WHITE)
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
		var base := Vector2(924-i*34,169+i*188)
		var center := base+Vector2(135,78)
		var ink := pink if i==1 else CYAN
		c.draw_line(base+Vector2(3,164),base+Vector2(825,164),Color(MUTED,.23),1.5)
		_plate(c,Rect2(base+Vector2(303,42),Vector2(14,29)),ink,8.)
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
			c.draw_set_transform((c.size-SCREEN)*.5,0.,scale)
		else: _keys(c,keys[i],center,ink)
		_text(c,names[i],base.x+340,base.y+72,37,Color.WHITE)
		_text(c,notes[i],base.x+340,base.y+124,28,MUTED)
	_plate(c,CONFIRM_RECT,CYAN,22.)
	_plate(c,Rect2(147,773,29,97),pink,22.)
	_text(c,"知道了" if touch else "%s    知道了"%c.hint("A","ENTER"),365,835,34,Color("090c25"),true)
	for i in 2:
		var v:=Vector2(547+i*18,821)
		c.draw_polyline(PackedVector2Array([v-Vector2(10,14),v+Vector2(4,0),v+Vector2(-10,14)]),Color("0c1130"),5.,true)
	_text(c,"可在「操作说明」中再次查看",165,928,25,MUTED)
