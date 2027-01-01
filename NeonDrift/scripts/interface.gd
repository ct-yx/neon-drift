extends Control
## One persistent menu layer. Layout/hit testing share a 1920x1080 reference space.
const C := Color("55f8ff")
const P := Color("ff357e")
const W := Color("fafaff")
const M := Color("b9b8da")
const G := Color("ffcb5d")
const DARK := Color("090822")
const A := Color("171136")
const SCREEN := Vector2(1920,1080)
const Book = preload("res://scripts/story.gd")
const ROOT := ["故事模式","操作说明","设置","退出游戏"]
const BREAK := ["继续疾驰","重新开始","设置","返回主菜单"]
const OPT := ["主音量","音乐音量","音效音量","语音播报","震屏强度","全屏显示","特效质量","画质目标帧率","显示清晰度","操作方式","对手难度","显示帧率","资源包"]
const QUALITY_IDS := [3,0,1,2] # Preserve stored medium/high/auto IDs.
const OPTIONS := [0,1,2,6,3,4,5,7,8,9,10,11] # Profile order, including the existing fullscreen shortcut.
const CHOICES := [["关","开"],["关","中","强"],["窗口","全屏"],["低","中","高","自动"],["自动","45","60","120"],["自动","70%","85%","100%","125%"],["自动","键鼠","触屏","手柄"],["弱","中","强"],["关","开"],["轻量","高清"]]
const TIER_ROW := 12
const CACHE_ROW := 13
var locked_until := 0.
var confirm_until := 0.
var cache_requested := false
const VOICE_ROW := 3
var banter := preload("res://scripts/menu_radio.gd").new()
const CTRL := ["油门","刹车","转向","漂移","喷氮气","侧移撞击","暂停 / 全屏","重开本局"]
const KEYS := ["W","S","A  /  D","转弯时自动","点按空格","双击 A 或 D","ESC  /  F11","R   ·   结算时"]
const PAD := ["RT  /  A","LT  /  B","左摇杆  /  十字键","转弯时自动","点按 X","方向 + RB","START / 设置","A   ·   选中重试"]
const RULES := ["起步与制动","氮气","漂移切弯","跳台飞跃","蚀日"]
const DETAILS := ["按住油门起步，松开滑行，刹车优先","接蓝钻或跟车补氮气，按住油门点一次喷一格","高速顺弯转向自动漂移，保持油门出弯弹射","货车看黄箭头，断桥和峡谷跳台需 420 km/h","保持油门，穿蓝环后点一次氮气反击"]
var game
var page: StringName = &""
var index := 0
var slide := 0.
var gallery:=preload("res://scripts/night_gallery.gd").new()
var idle := 0.
var age := 0.
var last_wheel := -1000
var closing := 0.
var preview_flash := 0.
var changed_at := -1.
var changed_row := -1

func preview_contact() -> void:
	if page in [&"menu",&"demo"] and preview_flash<=.08: preview_flash=.42

var axis_latch := Vector2.ZERO
var repeat_time := 0.
var drag := -1
var face := FontVariation.new()
var lean := FontVariation.new()
var display := FontVariation.new()
var small := FontVariation.new()
var backdrop: Texture2D
var key_visual: Texture2D
var veil := ColorRect.new()
var shade := ShaderMaterial.new()

func _ready() -> void:
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimHei"])
	system.font_weight = 700
	var menu_font: Font = system
	var text_font := ThemeDB.fallback_font
	if OS.has_feature("web"):
		menu_font = preload("res://assets/fonts/NotoSansSC-Preview.ttf")
		text_font = menu_font
	face.base_font = menu_font
	small.base_font = text_font
	small.variation_embolden = .49
	lean.base_font = text_font
	lean.variation_embolden = 1.15
	lean.variation_transform = Transform2D(Vector2(1.,.2),Vector2.DOWN,Vector2.ZERO)
	display.base_font = menu_font
	display.variation_embolden = .035
	display.variation_transform = Transform2D(Vector2(1.,.22),Vector2.DOWN,Vector2.ZERO)
	backdrop = _art("menu_bg.png")
	key_visual = _art("key_visual.png")
	veil.name = "LiveBackdrop"
	shade.shader = preload("res://shaders/interface.gdshader")
	veil.material = shade
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.show_behind_parent = true
	add_child(veil)

func _art(file: String) -> Texture2D:
	var path := "res://assets/art/"+file
	if ResourceLoader.exists(path): return load(path)
	return ImageTexture.create_from_image(Image.load_from_file(path))

func setup(root: Node) -> void:
	game = root

func is_panel() -> bool:
	return page in [&"menu",&"pause",&"settings",&"help",&"results",&"chapters",&"retry",&"summary",&"standings"]

func open(next: StringName, selected := 0) -> void:
	gallery.opened=false
	banter.open(self,next)
	page = next
	locked_until=0.
	confirm_until=0.
	cache_requested=false
	closing = 0.
	preview_flash = 0.
	changed_row = -1
	index = selected
	slide = index
	drag = -1
	axis_latch = Vector2.ZERO
	age = 0.
	idle = 0.
	visible = page!=&"" or game.story.active or game.phase==game.Phase.RUNNING
	veil.visible = page==&"menu" or page==&"pause"
	shade.set_shader_parameter("pause_mix",1. if page==&"pause" else 0.)
	queue_redraw()

func step(dt: float) -> void:
	if not visible: return
	if gallery.opened:
		queue_redraw()
		return
	age += dt
	preview_flash=maxf(0.,preview_flash-dt)
	if closing>0.:
		closing-=dt
		if closing<=0.: open(&"pause" if game.phase==game.Phase.PAUSED else &"menu",2)
		queue_redraw()
		return
	if page in [&"settings",&"pause"] or banter.pending!=&"" or game.profile.missed_dawn.active:
		banter.step(self,dt)
	if page==&"menu":
		idle += dt
		if idle>=15.: open(&"demo")
	if page==&"go" and age>.78:
		open(&"")
		return
	if is_panel() and axis_latch!=Vector2.ZERO:
		repeat_time -= dt
		if repeat_time<=0.:
			if page!=&"settings" or index!=VOICE_ROW or axis_latch.x==0.:
				_navigate(int(axis_latch.x),int(axis_latch.y))
			repeat_time = .16
	slide = lerpf(slide,float(index),1.-exp(-dt*21.))
	queue_redraw()

func _settings_count() -> int:
	return OPT.size() if game.web_display else 7

func _count() -> int:
	match page:
		&"settings": return _settings_count()+(2 if game.web_display else 1)
		&"chapters": return 10
		&"menu": return 4
		&"help",&"standings": return 1
		&"results",&"retry",&"summary": return 2
	return 4

func _focus(which: int) -> void:
	if index==which: return
	locked_until=0.
	confirm_until=0.
	if page==&"settings" and abs(which-index)>1: slide=which
	banter.focus(self,which)
	index = which
	Audio.play_once(&"ui_move")

func _navigate(dx: int, dy: int) -> void:
	idle = 0.
	if page==&"settings" and dx!=0 and index<_settings_count():
		_change(dx)
	elif page==&"chapters" and dy!=0:
		if index==9: _focus(6 if dy<0 else 0)
		elif index+dy*3 not in range(9): _focus(9)
		else: _focus(index+dy*3)
	elif page!=&"help":
		if page==&"settings" and game.web_display:
			const ORDER := [0,1,2,3,9,10,4,5,6,7,8,11,12,13,14]
			_focus(ORDER[posmod(ORDER.find(index)+(dy if dy!=0 else dx),ORDER.size())])
		else: _focus(posmod(index+(dy if dy!=0 else dx),_count()))

func _setting(row: int) -> int:
	if row==TIER_ROW: return int(JavaScriptBridge.get_interface("window").neonTier.next)
	if row==VOICE_ROW and banter.restore_in>0.: return 0
	var value := int(game.profile.settings[game.Profile.OPTIONS[OPTIONS[row]]])
	return QUALITY_IDS.find(value) if row==6 else value

func _apply_choice(row: int, value: int) -> void:
	if row==TIER_ROW:
		JavaScriptBridge.get_interface("window").neonTier.select(value)
	else:
		game.change_option(OPTIONS[row],QUALITY_IDS[value] if row==6 else value)

func _change(direction: int, wheel:=false) -> void:
	var v := _setting(index)
	if index<3: v += direction*5
	elif wheel: v = clampi(v+direction,0,CHOICES[index-3].size()-1)
	else: v = posmod(v+direction,CHOICES[index-3].size())
	if v==_setting(index): return
	changed_row=index
	changed_at=age
	_apply_choice(index,v)
	Audio.play_once(&"ui_move")

const GUIDE_BUTTON := Rect2(466,933,376,68)
const BOARD_BACK := Rect2(900,862,264,94)

func _back() -> void:
	Audio.play_once(&"ui_back")
	match page:
		&"help": open(&"menu",1)
		&"chapters": open(&"menu",0)
		&"retry",&"standings": game.chapter_select()
		&"summary": game.home()
		&"settings": closing=.16
		&"pause": game.resume_run()
		&"results": game.home()
		&"menu": _focus(0)

func _accept() -> void:
	Audio.play_once(&"ui_select")
	match page:
		&"standings": game.continue_stage()
		&"menu":
			match index:
				0: open(&"chapters",maxi(0,game.profile.resume_race()))
				1: open(&"help")
				2: open(&"settings")
				3:
					if game.web_display: game.start_run()
					else: get_tree().quit()
		&"chapters":
			if index==9: _back()
			elif index>=game.profile.unlocked_races:
				locked_until=age+1.4
				Audio.play_once(&"ui_back")
			elif index%2: game.begin_express(index/2,game.film_auto,0.)
			else: game.begin_story(index/2,game.film_auto)
		&"retry":
			if index==0: game.start_run()
			else: game.chapter_select()
		&"summary":
			if index==0: game.chapter_select()
			else: game.home()
		&"pause":
			match index:
				0: game.resume_run()
				1: game.start_run()
				2: open(&"settings")
				3:
					if gallery.playing:gallery.return_to_book(self)
					else:game.home()
		&"help": _back()
		&"settings":
			if index==_count()-1: _back()
			elif index==CACHE_ROW:
				var cache=JavaScriptBridge.get_interface("window").neonCache
				if cache.state=="busy": return
				if confirm_until>age:
					confirm_until=0.
					cache_requested=true
					cache.clear()
				else: confirm_until=age+5.
			elif index>=3: _change(1)
		&"results":
			if index==0: game.start_run()
			else: game.home()

func _region(i: int) -> Rect2:
	match page:
		&"standings",&"depart": return Rect2(1210,862,596,94)
		&"menu": return Rect2(136,421+i*94,584,78)
		&"chapters":
			if i<9: return Rect2(136+556*(i%3),298+202*(i/3),532,182)
		&"pause": return Rect2(136,389+i*105,584,87)
		&"results",&"retry",&"summary": return Rect2(129+i*470,894,435,93)
		&"settings":
			if game.web_display and i==CACHE_ROW: return Rect2(1410,927,382,81)
			if i<_settings_count():
				if not game.web_display: return Rect2(136,285+90*i,1010,84)
				if i<4: return Rect2(128,290+88*i,802,82)
				if i in [9,10]: return Rect2(128,724+88*(i-9),802,82)
				return Rect2(990,290+86*(i-6 if i>=11 else i-4),802,81)
	return Rect2(131,927,302,81)

func _set_volume(p: Vector2) -> void:
	var row := _region(drag)
	var level := roundi(clampf((p.x-row.position.x-236.)/(row.size.x-360.),0.,1.)*100.)
	if level!=game.profile.settings[game.Profile.OPTIONS[drag]]:
		game.change_option(drag,level)

func _mouse(event: InputEventMouse) -> void:
	var p := (event.position-position)*SCREEN/size.max(Vector2.ONE)
	var click: bool = event is InputEventMouseButton and event.pressed
	if event is InputEventMouseButton and not event.pressed:
		if drag>=0: game.save_options()
		drag = -1
		return
	if click and event.button_index==MOUSE_BUTTON_RIGHT:
		_back()
		return
	if page==&"help" and click and event.button_index==MOUSE_BUTTON_LEFT and GUIDE_BUTTON.has_point(p):
		game.controls.guide.present(game.controls,true)
		return
	if page==&"standings" and click and event.button_index==MOUSE_BUTTON_LEFT and BOARD_BACK.has_point(p):
		_back()
		return
	if event is InputEventMouseMotion and drag>=0:
		_set_volume(p)
		return
	for i in _count():
		if not _region(i).has_point(p): continue
		_focus(i)
		if not click: return
		if page==&"settings" and i<_settings_count() and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			# A trackpad keeps sending inertial events after the fingers lift.
			var now := Time.get_ticks_msec()
			var gap := now-last_wheel
			last_wheel=now
			if gap>=155: _change(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1,true)
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if page==&"settings" and i<3 and p.x>_region(i).position.x+206.:
				drag = i
				_set_volume(p)
			elif page==&"settings" and i>=3 and i<_settings_count() and p.x>_region(i).position.x+215.:
				var choices: int = CHOICES[i-3].size()
				var row := _region(i)
				var choice := floori((p.x-row.position.x-216.)/((row.size.x-244.)/choices))
				changed_row=i
				changed_at=age
				choice=clampi(choice,0,choices-1)
				_apply_choice(i,choice)
			else: _accept()
		return

func handle(event: InputEvent) -> void:
	if closing>0. or banter.walkout>=0.: return
	if gallery.handle(self,event):return
	if event is InputEventMouse:
		if event is InputEventMouseMotion and event.relative.length()<1.: return
		idle = 0.
		_mouse(event)
		return
	if event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]: return
		if absf(event.axis_value)>.56: idle = 0.
		var v := signf(event.axis_value) if absf(event.axis_value)>.56 else 0.
		var old := axis_latch
		axis_latch[event.axis] = v
		if v!=0. and old!=axis_latch:
			_navigate(int(axis_latch.x),int(axis_latch.y))
			repeat_time = .38
		return
	if not event.is_pressed(): return
	idle = 0.
	var k: int = event.physical_keycode if event is InputEventKey else -1
	if event is InputEventKey and k==0: k = event.keycode
	var b: int = event.button_index if event is InputEventJoypadButton else -1
	if page==&"help" and (k==KEY_H or b==JOY_BUTTON_X):
		game.controls.guide.present(game.controls,true)
	elif k==KEY_ESCAPE or b==JOY_BUTTON_B: _back()
	elif page in [&"results",&"retry"] and k==KEY_R: game.start_run()
	elif b==JOY_BUTTON_START and page==&"pause": game.resume_run()
	elif b==JOY_BUTTON_START and page==&"menu": _accept()
	elif k in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] or b==JOY_BUTTON_A: _accept()
	elif k in [KEY_UP,KEY_W] or b==JOY_BUTTON_DPAD_UP: _navigate(0,-1)
	elif k in [KEY_DOWN,KEY_S] or b==JOY_BUTTON_DPAD_DOWN: _navigate(0,1)
	elif k in [KEY_LEFT,KEY_A] or b==JOY_BUTTON_DPAD_LEFT: _navigate(-1,0)
	elif k in [KEY_RIGHT,KEY_D] or b==JOY_BUTTON_DPAD_RIGHT: _navigate(1,0)

func _txt(s: String, x: float, y: float, px: int, ink: Color, font: Font, anchor:=0., glow:=false) -> void:
	var p := Vector2(x,y)
	if anchor!=0.: p.x -= roundf(font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*anchor)
	if glow:
		for v in [19,11,5]:
			draw_string_outline(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,v,Color(ink,.065*ink.a))
	draw_string(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _bar(x: float, y: float, w: float, h: float, c: Color, cut:=14.) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x+cut,y),Vector2(x+w,y),Vector2(x+w-cut,y+h),Vector2(x,y+h)]),c)

func _line(x1: float, y1: float, x2: float, y2: float, col: Color, width:=2.) -> void:
	draw_line(Vector2(x1,y1),Vector2(x2,y2),col,width,true)

func _arrow(x: float,y: float,ink: Color,scale_factor:=1.) -> void:
	_line(x,y-12.*scale_factor,x+11.*scale_factor,y,ink,4.*scale_factor)
	_line(x,y+12.*scale_factor,x+11.*scale_factor,y,ink,4.*scale_factor)

func _mark(x: float,y: float) -> void:
	for i in 3: _bar(x+i*17,y,27,26,P if i==2 else C,14.)

func _glowline(x: float,y: float,w: float,c: Color) -> void:
	for v in [19.,9.,4.,1.5]:
		_line(x,y,x+w,y,Color(c,c.a*(.78 if v<2. else .085)),v)

func _fade(left: float, right: float, top: float, bottom: float, c: Color, end: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(left,top),Vector2(right,top),Vector2(right,bottom),Vector2(left,bottom)]),PackedColorArray([c,end,end,c]))

func _base(tex: Texture2D, start: float) -> void:
	var offset := 735. if page==&"settings" else (230. if page==&"results" else 0.)
	draw_rect(Rect2(Vector2.ZERO,SCREEN),DARK)
	draw_texture_rect(tex,Rect2(Vector2(offset,0),SCREEN),false)
	draw_rect(Rect2(0,0,start,1080),Color(DARK,.94))
	_fade(start,1900.,0,1080,Color(DARK,.94),Color(DARK,.05))
	draw_rect(Rect2(1900,0,20,1080),Color(DARK,.05))
	draw_polygon(PackedVector2Array([Vector2(0,800),Vector2(1920,800),Vector2(1920,1080),Vector2(0,1080)]),
		PackedColorArray([Color(DARK,0.),Color(DARK,0.),Color(DARK,.72),Color(DARK,.72)]))

func _header(cn: String) -> void:
	_txt(cn,131,215,84,W,display)
	_glowline(149,253,135,P)

func _back_button() -> void:
	var on := index==_count()-1
	_bar(136,933,278,68,C if on else Color(A,.96))
	_txt("返回",168,978,26,DARK if on else W,face)
	_txt(game.controls.hint("B","ESC"),369,977,24,DARK if on else C,lean,1.)
	if page==&"settings" and not game.profile.save_ok: _txt("存档写入失败",466,976,21,P,face)

func _choice(i: int, cn: String, en: String, horizontal:=false) -> void:
	var r := _region(i)
	var q := 1.-clampf(absf(slide-i),0.,1.)
	var x := r.position.x+20.*q
	var y := r.position.y
	var w := r.size.x-20.
	var h := r.size.y
	var mid := y+h*.5
	if not horizontal and page in [&"menu",&"pause"]:
		if q>.02: _bar(x+2.,mid-16.,17.,31.,Color(C,q),10.)
		_txt(cn,x+34.,mid+12.,34,W.lerp(C,q),face)
		return
	var fill := Color(.053,.037,.16,.87).lerp(C,q)
	var type_color := W.lerp(DARK,q)
	_bar(x,y,w,h,fill,19.)
	_bar(x,y,24.,h,P if q>.55 else Color(C,.52),19.)
	if q>.1:
		_glowline(x+21.,y,w-23.,Color(C,q))
		_glowline(x+1.,y+h,w-23.,Color(C,q))
	_txt(cn,x+52.,mid+12.,32,type_color,face)
	if horizontal: _txt(en,x+w-83.,mid+8.,18,M.lerp(DARK,q),lean,1.)
	if q>.4:
		_arrow(x+w-57.,mid,DARK)
		_arrow(x+w-45.,mid,DARK)
	elif not horizontal:
		_line(x+w-55.,mid,x+w-40.,mid,M,2.)

# A slanted geometric wordmark. Each path uses a 7 by 10 unit grid.
const LETTERS := [
	[[0,10,0,0,7,10,7,0]], [[7,0,0,0,0,10,7,10],[0,5,5.9,5]],
	[[1,0,6,0,7,1,7,9,6,10,1,10,0,9,0,1,1,0]], [[0,10,0,0,7,10,7,0]],
	[[0,0,5,0,7,2,7,8,5,10,0,10,0,0]], [[0,10,0,0,6,0,7,1,7,4,6,5,0,5],[3,5,7,10]],
	[[0,0,0,10]], [[7,0,0,0,0,10],[0,5,5.5,5]], [[0,0,7,0],[3.5,0,3.5,10]]
]
var logo_strokes: Array[PackedVector2Array] = []

# One optical master for the menu, small cockpit badge and final credits.
# The narrow I and open FT pair need individual advances.
func wordmark(canvas: Control, at: Vector2, ratio: float, ink: Color) -> void:
	_build_mark()
	canvas.draw_set_transform(at*canvas.size/SCREEN,0.,canvas.size/SCREEN*ratio)
	for stroke in logo_strokes:
		canvas.draw_polyline(stroke,ink,11.8,true)
	canvas.draw_set_transform(Vector2.ZERO,0.,canvas.size/SCREEN)

func _build_mark() -> void:
	if logo_strokes.is_empty():
		var u := 0.
		for i in LETTERS.size():
			if i==4: u+=26.
			for stroke in LETTERS[i]:
				var path := PackedVector2Array()
				for j in range(0,stroke.size(),2):
					path.append(Vector2(u+stroke[j]*6.55-stroke[j+1]*1.75,stroke[j+1]*6.3))
				logo_strokes.append(path)
			u += [70.,71.,72.,71.,72.,70.,24.,55.,66.][i]

func _logo() -> void:
	_build_mark()
	_txt("霓驰",138,266,166,P,display)
	_txt("霓驰",144,258,166,C,display,0.,true)
	_txt("霓驰",141,261,166,W,display)
	for i in 3:
		_bar(527.+i*55.,134,71,122,Color(P if i==2 else C,.94),36.)
	draw_set_transform(Vector2(157.,305.)*size/SCREEN,0.,size/SCREEN)
	for i in logo_strokes.size():
		var tint := C if i<5 else P
		for thick in [35.,22.,14.,10.]:
			draw_polyline(logo_strokes[i],Color(tint,.073 if thick>14. else .93),thick,true)
		draw_polyline(logo_strokes[i],Color(W,.9),5.7,true)
	draw_set_transform(Vector2.ZERO,0.,size/SCREEN)

func _menu() -> void:
	_logo()
	for i in ROOT.size():
		_choice(i,"无尽模式" if game.web_display and i==3 else ROOT[i],"")

func _pause() -> void:
	_header("暂停")
	var total:int=game.arcade.score+(game.story.total if game.story.active else 0)
	var distance:float=game.story.travel(game.distance) if game.story.active else game.distance
	_txt("%08d"%total,142,325,40,W,lean)
	_txt("%.3f  KM"%(distance/1000.),422,325,33,C,lean)
	_txt("连击  %d     ×%.2f    /    氮气  %d%%"%[game.arcade.chain,game.arcade.multiplier,roundi(game.arcade.energy)],142,376,24,W,face)
	if game.story.link:
		_txt(Book.LINKS[game.story.chapter]+"   第 %d 名"%game.traffic.rank,606,376,24,C,face)
	elif game.story.active and not game.boss():
		var id:int=Book.CHALLENGERS[game.story.chapter]
		var gap:float=game.distance-game.traffic.rivals[id].s
		var lead:="领先" if gap>=0. else "落后"
		_txt(lead+Book.DRIVERS[id]+"  %d 米"%roundi(absf(gap)),606,376,24,C,face)
	for i in 4: _choice(i,"返回追日相册" if gallery.playing and i==3 else BREAK[i],"")

func _setting_group(x:float,y:float,title:String,tag:String,ink:Color) -> void:
	_bar(x+7,y-25,14,25,ink,7.)
	_txt(title,x+36,y,29,W,face)
	_txt(tag,x+788,y,23,ink,lean,1.)
	_line(x,y+15,x+800,y+15,Color(ink,.52))

func _settings() -> void:
	draw_texture_rect(backdrop,Rect2(Vector2.ZERO,SCREEN),false)
	draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(DARK,.77))
	var reveal := smoothstep(0.,.28,age) if closing<=0. else smoothstep(0.,.16,closing)
	draw_set_transform(Vector2((reveal-1.)*124.,0.)*size/SCREEN,0.,size/SCREEN)
	_txt("设置",127,166,76,W,display)
	_mark(341,129)
	if game.web_display:
		_setting_group(128,257,"声音","01   AUDIO",C)
		_setting_group(128,694,"驾驶","02   DRIVE",P)
		_setting_group(990,257,"画面","03   DISPLAY",C)
		_txt(game.web_display.status() if not (game.web_display.testing and game.phase==game.Phase.PAUSED) else "恢复游戏后测试",1780,159,24,M,face,1.)
	for i in _settings_count():
		var row := _region(i)
		var x := row.position.x
		var y := row.get_center().y
		var w := row.size.x
		var q := 1.-minf(1.,absf(slide-i))
		var ink := P if i==9 or i==10 else C
		var val := _setting(i)
		var pulse := 1.-smoothstep(0.,.24,age-changed_at) if i==changed_row else 0.
		draw_rect(row,Color(DARK,.78))
		_fade(x,x+w,row.position.y,row.end.y,Color(ink,.22*q),Color(ink,.02))
		if q>.01: _bar(x,y-24*q,7.,48*q,ink,2.)
		_txt(OPT[i],x+26+9*q,y+10,28,W if index==i else M,face)
		if i<3:
			var filled := val*(w-360.)*.01
			_line(x+236,y,x+w-124,y,Color(M,.33),5.)
			_line(x+236,y,x+236+filled,y,ink,5.)
			draw_circle(Vector2(x+236+filled,y),15.+q*4.,Color(ink,.22),true,-1.,true)
			draw_circle(Vector2(x+236+filled,y),8.,W,true,-1.,true)
			_txt("%d%%"%val,x+w-27,y+11,30,ink,lean,1.)
		else:
			var names:Array = CHOICES[i-3]
			var span := (w-244.)/names.size()
			for j in names.size():
				var left := x+216.+span*j
				if val==j:
					_bar(left,y-26,span-4.,52,ink.lerp(W,pulse*.55),10.)
				elif j>0 and j!=val+1: _line(left,y-12,left,y+12,Color(M,.28))
				_txt(names[j],left+span*.5-2,y+9,24,DARK if val==j else M,face,.5)
	if game.web_display:
		var r:=_region(CACHE_ROW)
		var focused:=index==CACHE_ROW
		var asking:=confirm_until>age
		var label:="确认清空" if asking else "清空资源缓存"
		var hint:="保留存档和设置，下次启动需重新加载资源" if asking or focused else ""
		var tier=JavaScriptBridge.get_interface("window").neonTier
		if not asking and not focused:
			if not tier.saved: hint="无法记住资源选择，请允许网站存储"
			elif tier.active!=tier.next:
				hint="刷新后补齐高清资源，已缓存部分会复用" if tier.next==1 else "刷新后使用轻量资源，保留高清缓存"
			elif index==TIER_ROW: hint="改变贴图精度，刷新页面后生效"
		if cache_requested and not asking and focused:
			match JavaScriptBridge.get_interface("window").neonCache.state:
				"busy": label="正在清空…"
				"done": hint="资源缓存已清空，存档和设置已保留"
				"failed": hint="缓存清空失败，请重试"
		var ink:=P if asking else C
		_bar(r.position.x,933,r.size.x-12.,68,ink if focused else Color(A,.96))
		_txt(label,r.get_center().x,978,26,DARK if focused else W,face,.5)
		_txt(hint,1374,977,22,M,face,1.)
	_back_button()
	draw_set_transform(Vector2.ZERO,0.,size/SCREEN)
	if reveal<1.: draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(DARK,1.-reveal))

func _icon(i: int, x: float, y: float) -> void:
	var shade_color: Color = [P,C,Color("48ffaf"),G,P][i]
	var c := shade_color
	match i:
		0:
			draw_polyline(PackedVector2Array([Vector2(x,y-29),Vector2(x+23,y-21),Vector2(x+18,y+11),Vector2(x,y+29),Vector2(x-18,y+11),Vector2(x-23,y-21),Vector2(x,y-29)]),c,4.,true)
			_line(x,y-14,x,y+12,c,5.)
			_line(x-12,y-2,x+12,y-2,c,5.)
		1:
			for side in [-1,1]:
				_line(x,y-30,x+side*19.,y,c,4.)
				_line(x,y+30,x+side*19.,y,c,4.)
			_line(x-19,y,x+19,y,c)
			_line(x,y-30,x,y+30,c)
		2:
			for side in [-1,1]:
				_line(x+side*27.,y+23,x+side*27.,y-11,c,4.)
				_line(x+side*27.,y-11,x+side*15.,y-24,c,4.)
			_line(x-15,y-24,x+15,y-24,c,4.)
			_arrow(x-6,y+3,c,1.1)
		3:
			for j in 3: _arrow(x-25+j*16,y,c,1.25)
		4:
			_line(x-28,y-22,x+28,y-22,G,6.)
			_line(x,y-20,x,y+25,c,6.)
			_line(x-26,y+26,x+26,y+26,G,3.)

func _help() -> void:
	_base(backdrop,890.)
	draw_rect(Rect2(0,0,1920,1080),Color(DARK,.27))
	_header("操作说明")
	var hot := GUIDE_BUTTON.has_point(get_local_mouse_position()*SCREEN/size.max(Vector2.ONE))
	_bar(GUIDE_BUTTON.position.x,GUIDE_BUTTON.position.y,GUIDE_BUTTON.size.x,GUIDE_BUTTON.size.y,C if hot else Color(A,.96))
	_txt("重看新手教程",503,978,26,DARK if hot else W,face)
	_txt(game.controls.hint("X","H"),796,977,24,DARK if hot else C,lean,1.)
	if not game.controls.touch and not game.pad: _txt("R   回溯 3 秒",915,235,27,C,face,1.)
	_bar(134,292,823,575,Color(DARK,.83),22.)
	_bar(981,292,817,575,Color(DARK,.85),22.)
	_txt("驾驶操作",195,354,26,C,face)
	_txt("触屏" if game.controls.touch else "键盘",430,354,26,C,face)
	_txt("PS 手柄" if game.controls.playstation else "Xbox 手柄",708,354,26,C,face)
	_txt("赛道规则",1053,354,26,P,face)
	_glowline(184,381,727,C)
	_glowline(1036,381,705,P)
	for i in CTRL.size():
		var y := 425.+i*56.
		_txt(CTRL[i],195,y,25,W,face)
		_txt(game.controls.TOUCH_KEYS[i] if game.controls.touch else KEYS[i],430,y,22,C,face)
		_txt(game.controls.PS_KEYS[i] if game.controls.playstation else PAD[i],708,y,22,M,face)
		if i<7: _line(185,y+19,898,y+28,Color(M,.17),1.)
	for i in RULES.size():
		var y := 436.+i*89.
		_icon(i,1080,y-4)
		_txt(RULES[i],1147,y-8,25,W,face)
		_txt(DETAILS[i],1147,y+24,21,M,face)
	_back_button()
	if not game.controls.touch and not game.pad: _txt("Q    退出",1745,975,23,W,face,1.)

func _results() -> void:
	_base(key_visual,474.)
	_header("疾驰结算")
	if game.new_record:
		_bar(619,145,306,62,G,16.)
		_glowline(633,145,289,G)
		_txt("NEW RECORD",770,189,32,DARK,lean,.5)
	var state = game.arcade
	_txt("最 终 分 数",146,321,22,C,face)
	var size_px := mini(106,roundi(840./maxi(8,str(state.score).length())))
	_txt("%08d"%state.score,131,436,size_px,W,lean,0.,true)
	_txt("历史最高",779,367,24,M,face)
	_txt("%08d"%game.profile.high,775,427,38,G if game.new_record else C,lean)
	var vals := ["%.3f km"%(game.distance*.001),"%.2f s"%game.elapsed,
		"%d"%state.cells,"%d"%state.near_misses,"%d"%state.best,"%.2f s"%state.boost_seconds,
		"%d km/h"%roundi(state.peak_speed*3.6),"%d"%game.profile.runs]
	var labels := ["行驶距离","存活时间","补给拾取","近失次数","最高连击","助推时长","最高时速","累计局数"]
	for i in labels.size():
		var x := 146.+i%2*466.
		var y := 503.+floorf(i/2.)*83.
		_bar(x-8.,y,433,71,Color(A,.84),13.)
		_txt(labels[i],x+21.,y+46.,23,M,face)
		_txt(vals[i],x+388.,y+48.,31,W,lean,1.)
	_choice(0,"再次疾驰",game.controls.hint("A","ENTER"),true)
	_choice(1,"返回主菜单",game.controls.hint("B","ESC"),true)
	if not game.profile.save_ok: _txt("存档写入失败",146,1036,22,P,face)

func _countdown() -> void:
	var go := page==&"go"
	var t:float = age if go else (60-game.count_ticks%60)%60/60.
	var ready:bool = not game.demo and not go and game.count_ticks<=game.START_WINDOW
	var ink := Color("56ffbc") if go or ready else P
	var alpha := 1.-smoothstep(.35,.75,t) if go else 1.
	var pulse := 1.-smoothstep(0.,.24,t)
	for i in 3:
		var x := 838.+i*84.
		_bar(x-4.,481.,84.,21.,Color(DARK,.82*alpha),8.)
		var lit:bool = go or i<Book.COUNT_SECONDS-ceili(game.count_ticks/60.)+1
		var lamp := Color(ink if lit else M,alpha if lit else .28*alpha)
		_bar(x,485.,76.,13.,lamp,6.)
		if lit: _glowline(x+5.,491.,66.,Color(lamp.lerp(W,.55),alpha*(.36+.64*pulse)))

func _caption(s:String,y:float,px:int,font:Font,ink:Color) -> void:
	var x:=960.-roundf(font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5)
	draw_string_outline(font,Vector2(x,y+2.),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,9,Color(DARK,.38*ink.a))
	# Strong enough to read over the white flash at dawn.
	draw_string_outline(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,6,Color(DARK,.92*ink.a))
	draw_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func radio_driver() -> int:
	if Audio.radio_active() and Audio.public_calls.has(Audio.radio_key):
		return Audio.public_calls[Audio.radio_key]
	return -1

func _radio_caption() -> void:
	var t:=Audio.radio_left
	var a:=smoothstep(0.,.18,t)
	var s:String=Audio.radio_text
	var y:=830. if page==&"retry" else (1042. if page in [&"summary",&"standings",&"depart"] else 990.)
	# Subtitles wait for the punch line too, including during the replay.
	match Audio.radio_key:
		&"gold":
			var cut:=s.find("。")+1
			if cut<s.length(): s=s.left(cut) if t>Audio.sounds[&"gold"].get_length()-1.5 else s.substr(cut)
		&"bean_deck":
			var cut:=s.find("。")+1
			s=s.left(cut) if t>1.09 else s.substr(cut)
		&"bean_list":
			var words:=s.split("、")
			if t>6.93: s="、".join(words.slice(0,3))
			elif t>4.64: s="、".join(words.slice(3,7))
			elif t>3.01: s="、".join(words.slice(7,9))
			else: s="、".join(words.slice(9))
		&"radio_01",&"last_race":
			var cut:=s.rfind("。",s.length()-2)+1
			if cut>0 and cut<s.length(): s=s.left(cut) if t>Audio.BRIEFING_TAIL else s.substr(cut)
		&"lap_turn",&"lap_right":
			var cut:=s.find("？")+1
			var later:=3.96 if Audio.radio_key==&"lap_turn" else 3.42
			s=s.left(cut) if t>later else s.substr(cut)
		&"take_middle",&"take_stop",&"take_under":
			var cut:=s.find("。")+1
			var later:=1.52 if Audio.radio_key==&"take_middle" else (2.45 if Audio.radio_key==&"take_under" else 1.8)
			s=s.left(cut) if t>later else s.substr(cut)
		&"cover_l",&"cover_r":
			var q:=s.find("？")+1
			var excuse:=s.rfind("给雨燕")
			if t>3.55: s=s.left(q)
			elif t>1.25: s=s.substr(q,excuse-q)
			else: s=s.substr(excuse)
		&"count_in",&"count_jump",&"book_l",&"book_r",&"admit":
			var cut:=s.find("。")+1
			var later:=.97
			if Audio.radio_key==&"count_jump":
				cut=s.rfind("！")+1
				later=2.48
			elif Audio.radio_key==&"admit":
				cut=s.find("雨燕")
				later=2.04
			elif Audio.radio_key!=&"count_in": later=1.66
			s=s.left(cut) if t>later else s.substr(cut)
		&"outtake":
			if t>2.57:
				s=Audio.TOWER[&"take_two"]+("底下。" if t<3.55 else "")
			else: s=Audio.TOWER[&"keep_take"]
	# A soft band keeps her words readable over the white flash at dawn.
	if not s.is_empty():
		var w:float=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,31).x+56.
		draw_rect(Rect2(960.-w*.5,y-37.,w,50.),Color(DARK,.42*a))
	_caption(s,y,31,face,Color(W,a))

func _draw() -> void:
	if position.x>0. and (page in [&"settings",&"chapters",&"help",&"intro",&"standings",&"summary",&"results"] or gallery.opened):
		var edge := position.x
		for x in [-edge,size.x]: draw_rect(Rect2(x,0,edge,size.y),DARK)
	draw_set_transform(Vector2.ZERO,0.,size/SCREEN)
	if game.rewind.feedback>0. and game.phase==game.Phase.RUNNING:
		var a:float = smoothstep(0.,.25,game.rewind.feedback)
		_bar(808,175,304,59,Color(DARK,.76*a),14.)
		_txt("◀◀   -%.1f s"%game.rewind.seconds_back,960,216,34,Color(C,a),lean,.5)
	if preview_flash>0. and game.phase==game.Phase.ATTRACT:
		var red := Color(1.,.025,.12,.48*smoothstep(0.,.42,preview_flash))
		_fade(0.,220.,0.,1080.,red,Color(red,0.))
		_fade(1700.,1920.,0.,1080.,Color(red,0.),red)
		for y in [0.,1080.]:
			var end := 110. if y==0. else 970.
			draw_polygon(PackedVector2Array([Vector2(0,y),Vector2(1920,y),Vector2(1920,end),Vector2(0,end)]),PackedColorArray([red,red,Color(red,0.),Color(red,0.)]))
	if gallery.opened:
		gallery.draw(self)
		return
	match page:
		&"intro":
			var alpha := smoothstep(1.5,2.05,age)*(.83+.17*cos(age*3.1))
			if alpha>0.:
				_bar(1588,953,262,62,Color(DARK,alpha*.66))
				_bar(1588,953,9,62,Color(C,alpha),5.)
				_txt("点击跳过" if game.controls.touch else "任意键跳过",1816,994,23,Color(W,alpha),face,1.)
		&"menu":
			_menu()
			if game.web_display and game.web_display.testing: _txt(game.web_display.status(),1816,1008,23,M,face,1.)
		&"chapters": _chapters()
		&"grid": _arrival()
		&"cross": _crossing()
		&"standings",&"depart": _standings()
		&"retry": _retry()
		&"summary": _summary()
		&"help": _help()
		&"settings": _settings()
		&"pause": _pause()
		&"results": _results()
		&"count",&"go": _countdown()

	if page in [&"menu",&"chapters"] or (page==&"summary" and not game.story.auto): gallery.button(self)
	if page==&"ending": _end_titles()
	if Audio.voice_enabled and Audio.menu_left>0.:
		_caption(Audio.TOWER[Audio.menu_key],978. if game.profile.save_ok else 1042.,30,face,Color(W,smoothstep(0.,.18,Audio.menu_left)))
	elif Audio.radio_active() and page not in [&"pause",&"settings",&"help"]:
		_radio_caption()

	# Match both ends on a deep indigo wash instead of a single black frame.
	var wash:=0.
	if page==&"ending":
		wash=smoothstep(game.eclipse.END-.56,game.eclipse.END,game.eclipse.death)
	elif page==&"summary":
		wash=1.-smoothstep(0.,.56,age)
	if wash>0.: draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(.104,.079,.19,wash))

func _end_titles() -> void:
	var b=game.eclipse
	var t:float=b.death
	if b.daylight>.02:
		var c:Camera3D=game.camera
		var sun:=(c.unproject_position(c.global_position+Vector3(-.295,.118,-1.)*250.)-position)*SCREEN/size
		var line:=SCREEN*.5-sun
		for i in 4:
			var a:Vector2=sun+line*[.46,1.25,1.72,2.1][i]
			var r:float=[11.,22.,65.,102.][i]
			var glint:=Color("9be8ff") if i==2 else Color("ffd59d")
			for j in 12:
				glint.a=(.008 if i<2 else .004)*b.daylight
				draw_circle(a,r*(1.-float(j)/13.),glint)
			glint.a=.046*b.daylight
			draw_arc(a,r,0.,TAU,80,glint,1.3,true)
	var boom:=.87*exp(-t*5.)+.33*exp(-absf(t-2.74)*8.)
	if boom>.01: draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(1.,.85,.74,boom))
	if b.white>0.: draw_rect(Rect2(Vector2.ZERO,SCREEN),Color(W.lerp(Color.WHITE,.95),b.white))
	if t<b.ROLL-.5: return
	var y:float=1130.-(t-b.ROLL)*65.
	var ink:=Color("241940")
	var q:=smoothstep(b.ROLL-.5,b.ROLL+2.,t)*(1.-smoothstep(b.END-3.,b.END,t))
	gallery.credits(self,t-b.ROLL)
	_fade(0.,790.,0,1080,Color(1.,.92,.89,.67*q),Color(1.,.92,.89,0))
	var names:=["霓驰","NEON DRIFT","黄昏网格","午夜通量","紫外禁区","雨城峡谷","蚀日","感谢游玩"]
	var offsets:=[0,79,403,566,729,892,1055,2400]
	for i in names.size():
		var row:float=y+offsets[i]
		if row<0 or row>1160: continue
		var a:=smoothstep(32.,194.,row)*(1.-smoothstep(953.,1125.,row))*q
		if i==1:
			wordmark(self,Vector2(144,row-38.),.56,Color(ink,a))
		elif i>=2 and i<=6:
			_txt("0%d"%(i-1),133,row,24,Color("c44558",a),lean)
			_txt(names[i],200,row,47,Color(ink,a),display)
			_txt(Book.TITLES[i-2],201,row+45.,23,Color(ink,a*.8),lean)
		else:
			_txt(names[i],135,row,108 if i==0 else 62,Color(ink,a),display)
	var credits:=[
		["引擎","Godot 4.7.1"],
		["程序","Astra 6.3"],
		["音效","Astra 6.3"],
		["音乐生成","Suno"],
		["电台配音","Fish Audio S3-Pro"],
		["模型","Astra 6.3 · Blender"],
		["场景美术","Astra 6.3 · Godot"],
	]
	for i in credits.size():
		var row:float=y+1330.+i*138.
		if row < -65. or row > 1125.: continue
		var a:=smoothstep(32.,194.,row+30.)*(1.-smoothstep(953.,1125.,row+30.))*q
		_txt(credits[i][0],135,row,28,Color("ab324e",a),display)
		_txt(credits[i][1],135,row+60.,48,Color(ink,a),lean)

func _emblem(i: int, at: Vector2, color: Color) -> void:
	for k in range(8,0,-1):
		draw_circle(at,72.+k*9.,Color(color,.025))
	match i:
		0:
			for j in range(-9,10):
				var r := sqrt(78.*78.-float(j*j)*64.)
				_line(at.x-r,at.y+j*8,at.x+r,at.y+j*8,color,7.-smoothstep(-3.,10.,j)*5.)
		1:
			for j in 4:
				draw_arc(at+Vector2(0,12*j-18),73-j*8.,0.,TAU,72,Color(color,1.-.15*j),5.,true)
			_line(at.x-99,at.y,at.x+99,at.y,W,3.)
		2:
			for j in 4:
				var r := 90.-18*j
				draw_polyline(PackedVector2Array([at+Vector2(-r,r*.68),at+Vector2(0,-r),at+Vector2(r,r*.68),at+Vector2(-r,r*.68)]),Color(color,1.-.13*j),4.,true)
		3:
			for k in range(-5,6):
				var x := at.x+k*17.
				var h := 31.+fposmod(77.*k,67.)
				_line(x,at.y+62,x,at.y+20-h,color,12.)
				_line(x,at.y+41,x,at.y+68,Color(A,.8),5.)
				_line(x+6,at.y-71,x+15,at.y-101,Color(C,.6),2.)
		4:
			draw_circle(at,75.,color)
			draw_circle(at+Vector2(9,-9),72.,DARK)
			_glowline(at.x-97,at.y,194,color)

func _link_emblem(i:int, ink:Color) -> void:
	match i:
		0:
			for k in 3:
				draw_arc(Vector2(-46+k*30,0),60.,-1.65,1.65,48,ink,7.,true)
			_line(-93,0,97,0,ink,5.)
		1:
			for k in 3:
				var y:=float(k*37-69)
				draw_polyline(PackedVector2Array([Vector2(-86,y),Vector2(0,y+56),Vector2(86,y)]),ink,8.,true)
		2:
			for k in 4:
				var r:=90.-k*19.
				draw_polyline(PackedVector2Array([Vector2(-r,0),Vector2(0,-r),Vector2(r,0),Vector2(0,r),Vector2(-r,0)]),ink,5.,true)
		3:
			draw_arc(Vector2(0,12),63.,PI,TAU,48,ink,10.,true)
			for k in 4: _line(-96+k*14,14+k*15,96-k*14,14+k*15,ink,7.-k)
			for k in range(-2,3):
				var ray:=Vector2.UP.rotated(k*.52)
				draw_line(Vector2(0,12)+ray*76.,Vector2(0,12)+ray*96.,ink,5.,true)

func _chapters() -> void:
	_base(backdrop,210.)
	draw_rect(Rect2(0,0,1920,1080),Color(DARK,.42))
	_header("章节选择")
	var profile=game.profile
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		_txt("浏览器未开启存储，进度仅本次有效",1365,213,24,P,face,1.)
	elif not profile.save_ok:
		_txt("存档写入失败",1365,213,24,P,face,1.)
	elif profile.resume_race()>=0:
		_txt("继续第 %02d 关  ·  从本段起点恢复"%(profile.resume_race()+1),1365,213,24,C,face,1.)
	_txt("已解锁",1560,213,24,M,face,1.)
	_txt("%02d / 09"%profile.unlocked_races,1778,215,42,C,lean,1.)
	for i in 9:
		var r:=_region(i)
		var x:=r.position.x
		var y:=r.position.y
		var city:=i/2
		var link:=i%2==1
		var available:bool=i<profile.unlocked_races
		var active:=i==index and available
		var blocked:=not available and i==index and age<locked_until
		if blocked: x+=sin((locked_until-age)*48.)*maxf(0.,locked_until-age-1.1)*18.
		var ink:Color=[Color("5cffc6"),Color("ffb95e"),Color("fc88d9"),Color("ff936f")][city] if link else Book.COLORS[city]
		if not available: ink=ink.lerp(M,.45).darkened(.26)
		var best:Dictionary=profile.link_records[city] if link else profile.records[city]
		_bar(x,y,r.size.x,r.size.y,Color(DARK,.82 if available else .70),21.)
		_bar(x,y,r.size.x,r.size.y,Color(ink,.20 if active else .045),21.)
		if active:
			_glowline(x+21,y,r.size.x-21,ink)
			_glowline(x,y+r.size.y,r.size.x-21,ink)
			_bar(x,y,28,r.size.y,ink,21.)
		draw_set_transform(Vector2(x+90,y+92)*size/SCREEN,0.,size/SCREEN*(.62 if active else .54))
		if link: _link_emblem(city,ink)
		else: _emblem(city,Vector2.ZERO,ink)
		draw_set_transform(Vector2.ZERO,0.,size/SCREEN)
		_txt("%02d"%(i+1),x+173,y+44,29,ink,lean)
		_txt("决战" if i==8 else ("城际赛" if link else "城市赛"),x+236,y+43,20,ink,face)
		_txt(Book.LINKS[city] if link else Book.NAMES[city],x+169,y+99,42,W if available else M,display)
		if not available:
			var hint:=Color("ffb95e") if blocked else (W if i==index else M)
			if i==index: _bar(x,y,24,r.size.y,hint,21.)
			draw_arc(Vector2(x+185,y+139),7.,PI,TAU,16,hint,3.,true)
			draw_rect(Rect2(x+175,y+138,20,14),hint)
			_txt("完成第 %02d 关解锁"%i,x+209,y+153,21,hint,face)
		elif best.is_empty():
			_txt("开始" if active else "已解锁",x+174,y+153,23,ink,face)
		else:
			_txt(Book.timecode(best.time),x+174,y+153,20,W,lean)
			_txt("%d km/h"%best.peak_kmh if best.has("peak_kmh") else "—",x+293,y+153,18,M,lean)
			_txt("%08d"%best.points,x+493,y+153,19,ink,lean,1.)
			if i==8 and profile.cleared and i!=profile.resume_race(): _txt("已通关",x+487,y+43,20,ink,face,1.)
		if i==profile.resume_race(): _txt("继续",x+487,y+43,22,C,face,1.)
		if active and available: _arrow(x+464,y+81,ink,.88)
	_back_button()

func _header_shade(y:float,a:float) -> void:
	# Keep the route and rival readable when the sun passes behind them.
	var ink:=Color(DARK,.59*a)
	var clear:=Color(DARK,0.)
	var bottom:=y+218.
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(1920.,0.),Vector2(1920.,bottom),Vector2(0.,bottom)]),
		PackedColorArray([ink,ink,clear,clear]))

func _letterbox(amount:float) -> void:
	var h := 86.*amount
	draw_rect(Rect2(0.,0.,1920.,h),DARK)
	draw_rect(Rect2(0.,1080.-h,1920.,h),DARK)

func _wipe(seconds:float,ink:Color) -> void:
	# A single travelling shutter straddles both scenes. Its opaque centre
	# covers the road rebuild, including a skipped render on a slow frame.
	if absf(seconds)>.64: return
	var x := 960.+seconds*4900.
	_bar(x-1670.,0.,3340.,1080.,DARK,420.)
	for side:float in [-1.,1.]:
		var edge := x+side*1460.-210.
		for j in 6:
			var width := 38.+j*128.
			_bar(edge-width*.5,0.,width+420.,1080.,Color(ink,.095),420.)
		for j in 3:
			var w:float = [84.,19.,4.][j]
			var offset:float = [0.,98.,148.][j]
			_bar(edge+side*offset-w*.5,0.,w+420.,1080.,ink.lerp(W,.36*j),420.)

func _arrival() -> void:
	var i:int = game.story.chapter
	_letterbox(1.-smoothstep(.37,Book.GRID_SECONDS,age))
	_wipe(age,C if game.story.link else Book.COLORS[i])

func _crossing() -> void:
	var i:int = game.story.chapter
	var t: float = game.story.cross_time
	var shade_color: Color = C if game.story.link else Book.COLORS[i]
	var flash := 1.-smoothstep(0.,.48,t)
	if flash>0.:
		draw_rect(Rect2(0,0,1920,1080),Color(shade_color.lerp(W,.45),flash*.32))
	_letterbox(smoothstep(0.,.55,t))

func _standings() -> void:
	var st = game.story
	var i:int = st.chapter
	var row:Dictionary = st.pending
	var leaving := page==&"depart"
	var a := 1.-smoothstep(.02,.36,age) if leaving else smoothstep(0.,.28,age)
	var x := 113.-(1.-a)*76.
	var name_tag:String = Book.LINKS[i] if st.link else Book.NAMES[i]
	var next:String = Book.NAMES[i+1] if st.link else Book.LINKS[i]
	_letterbox(1.-a)
	_fade(0.,1920.,0.,1080.,Color(DARK,.97*a),Color(DARK,.25*a))
	_header_shade(300.,a)
	_bar(x+3.,91.,13.,24.,Color(P,a),7.)
	_bar(x+21.,91.,13.,24.,Color(C,a),7.)
	_txt("赛段 %02d    /    %s"%[i*2+int(st.link)+1,"城际赛" if st.link else "城市赛"],x+48.,114.,23,Color(C,a),face)
	_txt(name_tag,x-6.,218.,80,Color(W,a),display)
	_txt("冲线排名",x+692.,208.,27,Color(M,a),face,1.)
	_glowline(x,250.,700.,Color(C,a))
	_txt("名次",x+34.,301.,23,Color(M,a),face)
	_txt("车手",x+172.,301.,23,Color(M,a),face)
	_txt("用时 / 剩余距离",x+656.,301.,23,Color(M,a),face,1.)
	for n:int in row.standings.size():
		var car:Dictionary=row.standings[n]
		var id:int=car.driver
		var you:=id<0
		var show_row:=a if leaving else smoothstep(n*.038,n*.038+.22,age)
		var left:=x-43.*(1.-show_row)
		var y:=324.+n*82.
		var ink:=DARK if you else W
		var paint:Color=P if you else game.traffic.COLORS[id]
		_bar(left,y,700.,75.,Color(C,show_row) if you else Color(A,.84*show_row),16.)
		_bar(left,y,24.,75.,Color(paint,show_row),16.)
		_txt("%02d"%(n+1),left+40.,y+53.,38,Color(G if n==0 and not you else ink,show_row),lean)
		_txt("霓驰" if you else Book.DRIVERS[id],left+171.,y+50.,32,Color(ink,show_row),display)
		if you or (not st.link and id==Book.CHALLENGERS[i]):
			_txt("你" if you else "对手",left+269.,y+48.,21,Color(DARK if you else paint.lightened(.35),show_row),face)
		var value := Book.race_time(car.time) if car.time<INF else "%d m"%ceili(car.remaining)
		_txt(value,left+654.,y+50.,31,Color(ink if you or car.time<INF else M,show_row),lean,1.)
	_txt("累计用时",x,923.,24,Color(M,a),face)
	_txt(Book.race_time(st.seconds),x+133.,927.,33,Color(W,a),lean)
	_txt("总分",x+412.,923.,24,Color(M,a),face)
	_txt("%08d"%st.total,x+690.,927.,33,Color(W,a),lean,1.)
	_personal_bests(row,a)
	gallery.card(self,a)
	if st.auto:
		_txt("自动驾驶    /    下一站    "+next,1790.,927.,31,Color(W,a),face,1.)
	elif a>0.:
		var mouse:=get_local_mouse_position()*SCREEN/size.max(Vector2.ONE)
		var back_hot:bool=not game.pad and BOARD_BACK.has_point(mouse)
		var back:=BOARD_BACK
		_bar(back.position.x,back.position.y,back.size.x,back.size.y,Color(C if back_hot else A,a),21.)
		_bar(back.position.x,back.position.y,7.,back.size.y,Color(C,a),21.)
		_txt("返回",back.position.x+(97. if game.controls.touch else 44.),922.,31,Color(DARK if back_hot else W,a),face)
		_txt(game.controls.hint("B","ESC"),back.end.x-38.,917.,22,Color(DARK if back_hot else C,a),lean,1.)
		var r:=_region(0)
		var hot:bool=not game.pad and r.has_point(mouse)
		var fill:=C.lerp(W,.52 if hot else 0.)
		_bar(r.position.x,r.position.y,r.size.x,r.size.y,Color(fill,a),21.)
		_bar(r.position.x,r.position.y,30.,r.size.y,Color(P,a),21.)
		_txt("返回追日相册" if gallery.playing else "下一关    "+next,1267.,922.,34,Color(DARK,a),display)
		_txt(game.controls.hint("A","ENTER"),1704.,917.,20,Color(DARK,a),lean,1.)
		for j in 2: _arrow(1738.+j*16.+(5. if hot else 0.),908.,Color(DARK,a))
	if leaving: _wipe(st.cross_time-Book.CROSS_SECONDS,Book.COLORS[i+1] if st.link else C)

func _personal_bests(row:Dictionary,a:float) -> void:
	var st=game.story
	var best:Dictionary = game.profile.link_records[st.chapter] if st.link else game.profile.records[st.chapter]
	var x:=1022.+(1.-a)*76.
	_bar(x-42.,69.,850.,392.,Color(DARK,.80*a),50.)
	_txt("个人成绩",x+25.,128.,26,Color(W,a),face)
	_txt("本场",x+434.,128.,23,Color(C,a),face,1.)
	_txt("历史最佳",x+744.,128.,23,Color(G,a),face,1.)
	_line(x+25.,154.,x+756.,154.,Color(M,.38*a))
	var keys:=["time","peak_kmh","rank","points"]
	for n in keys.size():
		var key:String=keys[n]
		var y:=216.+n*69.
		_txt(["用时","最高时速","名次","得分"][n],x+14.,y,26,Color(M,a),face)
		var improved:bool = best.has(key) and row.previous.has(key) and best[key]!=row.previous[key]
		if improved: _txt("新纪录",x+508.,y-4.,19,Color(G,a),face,.5)
		for col in 2:
			var source:Dictionary=best if col else row
			var value:="—"
			if source.has(key):
				match key:
					"time": value=Book.race_time(source.time)
					"peak_kmh": value="%d km/h"%source.peak_kmh
					"rank": value="%d / 6"%source.rank
					"points": value="%08d"%source.points
			_txt(value,x+434.+col*310.,y,34,Color(G if col else W,a),lean,1.)
	if st.auto or st.preview>0. or not game.profile.save_ok:
		var msg:="自动驾驶不计入纪录" if st.auto else ("试玩不计入纪录" if st.preview>0. else "存档写入失败")
		_txt(msg,1780.,508.,23,Color(W if st.auto or st.preview>0. else P,a),face,1.,true)

func _retry() -> void:
	_base(key_visual,411.)
	var st = game.story
	var p:float = (1.-float(game.eclipse.hp)/game.eclipse.HP) if game.boss() else st.progress(game.distance)
	var reason:="疾驰中断"
	var detail:="本段进度"
	if game.missed_lane!=0.:
		reason="错过跳台"
		detail="对准%s跳台，保持 420 km/h"%("右侧" if game.missed_lane>0. else "左侧")
	elif game.missed_jump:
		reason="起跳速度不足"
		detail="起跳 %d km/h   ·   至少需要 420 km/h"%floori(game.speed*3.6)
	_header(reason)
	_txt(Book.NUMBERS[st.chapter]+"    "+(Book.LINKS[st.chapter] if st.link else Book.NAMES[st.chapter]),142,378,48,W,display)
	_txt(detail,145,514,25,M,face)
	_txt("%.1f%%"%(p*100.),953,517,48,C,lean,1.)
	_bar(140,546,820,14,A,4.)
	_bar(140,546,maxf(5.,820.*p),14,C,4.)
	_txt("本段得分",145,680,26,M,face)
	_txt("%08d"%game.arcade.score,949,680,52,W,lean,1.)
	_choice(0,"从本段开头重来",game.controls.hint("A","ENTER"),true)
	_choice(1,"返回追日相册" if gallery.playing else "返回章节选择",game.controls.hint("B","ESC"),true)

func _summary() -> void:
	_base(key_visual,820.)
	_header("追日结算")
	var st = game.story
	_txt("%08d"%st.total,133,393,106,W,lean,0.,true)
	_txt("总用时",811,320,25,M,face)
	_txt(Book.timecode(st.seconds),806,388,59,C,lean)
	if st.link_seconds>0.:
		_txt("含城际赛段",1220,320,25,M,face)
		_txt("%s    +%08d"%[Book.timecode(st.link_seconds),st.link_points],1218,385,32,G,lean)
	var xs := [167.,479.,685.,925.,1150.,1365.,1595.]
	for i in xs.size(): _txt(["章节","用时","得分","最佳用时","最高分","对决","最高时速"][i],xs[i],484,24,C,face)
	for i in st.rows.size():
		var row: Dictionary = st.rows[i]
		var x: int = row.chapter
		var old: Dictionary = row.previous
		var best: Dictionary = game.profile.records[x]
		var y: float = 499.+i*64.
		_bar(133,y,1640,62,Color(A,.9),12.)
		_bar(133,y,24,62,Book.COLORS[x],12.)
		_txt("%02d    %s"%[x*2+1,Book.NAMES[x]],xs[0],y+42,27,W,face)
		_txt(Book.race_time(row.time),xs[1],y+42,29,W,lean)
		_txt("%08d"%row.points,xs[2],y+42,29,W,lean)
		_txt(Book.race_time(best.time) if best else "—",xs[3],y+42,27,M,lean)
		_txt("%08d"%best.points if best else "—",xs[4],y+42,27,M,lean)
		_txt("%d km/h"%row.peak_kmh if row.has("peak_kmh") else "—",xs[6],y+42,25,W,lean)
		if x<Book.CHALLENGERS.size():
			var name_tag:String=Book.DRIVERS[Book.CHALLENGERS[x]]
			_txt("%s   %s   第%d名"%[name_tag,"胜" if row.won else "负",row.rank],xs[5],y+41,23,G if row.won else M,face)
		else: _txt("击落蚀日",xs[5],y+41,23,G,face)
		if not st.auto and st.preview==0. and row.points>old.get("points",0): _txt("NEW",xs[2]+169,y+39,17,G,lean)
	if game.profile.story_best>0:
		_txt("全程最佳     %08d        %s"%[game.profile.story_best,Book.timecode(game.profile.story_fastest)],146,849,27,G,face)
	_choice(0,"返回追日相册" if gallery.playing else "返回章节选择",game.controls.hint("A","ENTER"),true)
	_choice(1,"返回主菜单",game.controls.hint("B","ESC"),true)
