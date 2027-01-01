extends RefCounted
## A lightbox over the existing menu or results. It leaves the selected
## chapter, the standings transition and the current race untouched.
const Route=preload("res://scripts/night_route.gd")
const Book=preload("res://scripts/story.gd")
const SCREEN:=Vector2(1920,1080)
const HERO:=Rect2(119,134,1682,598)
const POSTCARD:=Rect2(996,540,808,271)
const BACK:=Rect2(117,960,234,76)
const FULL:=Rect2(1254,961,263,72)
const PLAY:=Rect2(1530,961,266,72)
const TIPS:=[
	"穿过金色引信，点亮整座城市",
	"跟住云鲸的光带，飞过两段断桥",
	"冲上垂直回环，接通七个电极",
	"跟住牵引艇，进舱后锁定磁拖，等母舰弹射",
	"音墙变白时点按%s，找回消失的音乐",
	"同一段路跑两次，第二次超越自己的残影",
	"潜入江底，跟紧游动的电流",
	"跟住五位车手的尾流，接力穿过流星雨",
	"穿过蓝环开氮气，击穿装甲，回收碎甲并反射炮火"]
var opened:=false
var zoom:=false
var live:=false
var slot:=0
var latched:=false
var campaign=null
var playing:bool:
	get:return campaign!=null
var trial_stars:=0
var covers:Dictionary={}

func _slot(i:int) -> Rect2:
	return Rect2(119.+i*188.,833.,178.,91.)

func _name(i:int) -> String:
	return Book.NAMES[i/2] if i%2==0 else Book.LINKS[i/2]

func _key(ui) -> String:
	return ui.game.controls.hint("Y","G" if OS.has_feature("web") else "F6")

func _button(ui) -> Rect2:
	match ui.page:
		&"standings": return POSTCARD
		&"menu":return Rect2(1430,910,353,76)
		&"chapters":return Rect2(1430,929,353,76)
		&"summary":return Rect2(1388,899,385,83)
	return Rect2()

func _hover(ui,r:Rect2) -> bool:
	return not ui.game.pad and r.has_point(ui.get_local_mouse_position()*SCREEN/ui.size.max(Vector2.ONE))

func _activate(ui) -> void:
	var album=ui.game.night.album
	album.load_book()
	live=ui.page in [&"standings",&"summary"]
	if live and album.race>=0:slot=album.race
	elif ui.page==&"chapters":slot=mini(8,ui.index)
	elif album.available()>0 and album.get_photo(slot).is_empty():
		for j in range(8,-1,-1):
			if not album.get_photo(j).is_empty():
				slot=j
				break
	opened=true
	zoom=false
	latched=false
	ui.idle=0.
	ui.axis_latch=Vector2.ZERO
	Audio.play_once(&"ui_select")
	ui.queue_redraw()

func browse(ui,which:int) -> void:
	_activate(ui)
	slot=which

func return_to_book(ui) -> void:
	var at:int=ui.game.night.race
	ui.game.home()
	browse(ui,at)

func _turn(ui,j:int) -> void:
	slot=posmod(j,9)
	if zoom and ui.game.night.album.get_photo(slot,live).is_empty():zoom=false
	Audio.play_once(&"ui_move")
	ui.queue_redraw()

func _toggle(ui) -> void:
	if not ui.game.night.album.get_photo(slot,live).is_empty():
		zoom=not zoom
		Audio.play_once(&"ui_select")
		ui.queue_redraw()

func _back(ui,all_pages:=false) -> void:
	if not zoom or all_pages: opened=false
	zoom=false
	ui.idle=0.
	ui.axis_latch=Vector2.ZERO
	Audio.play_once(&"ui_back")
	ui.queue_redraw()

func handle(ui,event:InputEvent) -> bool:
	if ui.page not in [&"menu",&"chapters",&"standings",&"summary"]:return false
	if ui.page in [&"standings",&"summary"] and ui.game.story.auto:return false
	var key:=-1
	if event is InputEventKey and event.pressed:
		key=event.physical_keycode if event.physical_keycode else event.keycode
	var b:int=event.button_index if event is InputEventJoypadButton and event.pressed else -1
	var click:bool=event is InputEventMouseButton and event.pressed
	var p:=Vector2.ZERO
	if click:p=(event.position-ui.position)*SCREEN/ui.size.max(Vector2.ONE)
	if key in [KEY_F6,KEY_G] and (event.echo or event.ctrl_pressed or event.meta_pressed or event.alt_pressed): return false
	if key in [KEY_F6,KEY_G] or b==JOY_BUTTON_Y:
		if opened:_back(ui,true)
		else:_activate(ui)
		return true
	if not opened:
		if click and event.button_index==MOUSE_BUTTON_LEFT and _button(ui).has_point(p):
			_activate(ui)
			return true
		return false
	if not live and not zoom:
		var choose:bool=click and event.button_index==MOUSE_BUTTON_LEFT
		var full:bool=slot<8 and (key==KEY_F or b==JOY_BUTTON_START or (choose and FULL.has_point(p)))
		if full or key==KEY_R or b==JOY_BUTTON_X or (choose and PLAY.has_point(p)):
			ui.game.spotlight(slot,false,full)
			return true
	if key==KEY_ESCAPE or b==JOY_BUTTON_B: _back(ui)
	elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] or b==JOY_BUTTON_A: _toggle(ui)
	elif key in [KEY_LEFT,KEY_A,KEY_UP,KEY_W] or b in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_LEFT_SHOULDER]:_turn(ui,slot-1)
	elif key in [KEY_RIGHT,KEY_D,KEY_DOWN,KEY_S] or b in [JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_RIGHT_SHOULDER]:_turn(ui,slot+1)
	elif event is InputEventJoypadMotion and event.axis==JOY_AXIS_LEFT_X:
		if absf(event.axis_value)<.27: latched=false
		elif absf(event.axis_value)>.56 and not latched:
			latched=true
			_turn(ui,slot+signi(roundi(event.axis_value)))
	elif click:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:_back(ui)
			MOUSE_BUTTON_WHEEL_UP:_turn(ui,slot-1)
			MOUSE_BUTTON_WHEEL_DOWN:_turn(ui,slot+1)
			MOUSE_BUTTON_LEFT:
				if zoom or BACK.has_point(p):_back(ui)
				elif HERO.has_point(p):_toggle(ui)
				else:
					for j in 9:
						if _slot(j).has_point(p):_turn(ui,j)
	return true

func button(ui) -> void:
	var rect:=_button(ui)
	var x:=rect.position.x
	var y:=rect.position.y
	var hot:=_hover(ui,rect)
	ui._bar(x,y,rect.size.x,rect.size.y,Color(ui.C if hot else ui.A,.96),18.)
	ui._bar(x,y,24.,rect.size.y,ui.P,18.)
	var ink:Color=ui.DARK if hot else ui.W
	var cy:=rect.get_center().y
	ui.draw_rect(Rect2(x+46,cy-12.,38.,24.),ink,false,2.8)
	ui.draw_circle(Vector2(x+65.,cy),7.,ink,false,2.5,true)
	ui._line(x+57.,cy-16.,x+71.,cy-16.,ink,3.)
	ui._txt("追日相册",x+105,cy+11.,30,ink,ui.display)
	ui._txt(_key(ui),rect.end.x-43.,cy+8.,23,ui.DARK if hot else ui.C,ui.lean,1.)

func _fit(ui,pic:Texture2D,rect:Rect2,alpha:=1.) -> void:
	var size:=pic.get_size()
	var clip:=rect.size*minf(size.x/rect.size.x,size.y/rect.size.y)
	ui.draw_texture_rect_region(pic,rect,Rect2((size-clip)*.5,clip),Color(Color.WHITE,alpha))

func card(ui,a:float) -> void:
	var n=ui.game.night
	var book=n.album
	var x:=POSTCARD.position.x+76.*(1.-a)
	var y:=POSTCARD.position.y
	var tone:Color=Route.TINT[n.race]
	var hot:bool=ui.page==&"standings" and not ui.game.story.auto and _hover(ui,POSTCARD)
	ui._bar(x-27.,y,852.,271.,Color(ui.DARK,.81*a),38.)
	ui._line(x+7.,y,x+806.,y,Color(tone,a if hot else .45*a),2.)
	var rect:=Rect2(x+23.,y+21.,440.,225.)
	if not book.current.is_empty():
		_fit(ui,book.current.picture,rect,a)
		ui.draw_rect(rect,Color(tone,a if hot else .37*a),false,2.5)
	else:
		ui._emblem(n.race/2,rect.get_center(),tone)
	var dx:=x+498.
	ui._txt(Route.TITLES[n.race],dx,y+62.,38,Color(ui.W,a),ui.display)
	ui._txt("%s    %d / %d"%[n.GOAL[n.race],n.hits,n.target_count()],dx,y+109.,25,Color(tone,a),ui.face)
	ui._txt("星火已点亮" if n.won else "点亮星火还差 %d 次"%(ceili(n.target_count()*.6)-n.hits),dx,y+153.,23,Color(ui.G if n.won else ui.M,a),ui.face)
	if n.gained>0:ui._txt("+%d"%n.gained,x+766.,y+154.,24,Color(ui.W,a),ui.lean,1.)
	if ui.game.story.auto or book.status=="照片保存失败":
		ui._txt(book.status,dx,y+229.,22,Color(ui.M,a),ui.face)
	else:
		ui._txt(_key(ui)+"    追日相册",dx,y+229.,23,Color(ui.W if hot else ui.C,a),ui.face)
		ui._arrow(x+744.,y+221.,Color(ui.C,a),.72)

func _cover(ui,i:int) -> Texture2D:
	if not covers.has(i):covers[i]=ui._art("night/%02d.jpg"%(i+1))
	return covers[i]

func _empty(ui,tone:Color) -> void:
	_fit(ui,_cover(ui,slot),HERO,.89)
	ui._bar(144.,159.,157.,42.,Color(ui.DARK,.89),12.)
	ui._txt("赛道预览",220.,188.,20,tone,ui.face,.5)
	var tip:String=TIPS[slot]
	if slot==4:tip=tip%("油门上滑" if ui.game.controls.touch else ui.game.controls.hint("X","空格"))
	var x:=HERO.position.x
	var y:=HERO.end.y
	ui._bar(x+22.,y-118.,maxf(681.,tip.length()*29.+64.),97.,Color(ui.DARK,.86),19.)
	ui._line(x+49.,y-99.,x+49.,y-40.,tone,4.)
	ui._txt(tip,x+69.,y-73.,28,ui.W,ui.display)
	ui._txt("在追日模式跑完「"+_name(slot)+"」后收录你的照片",x+69.,y-39.,21,ui.M,ui.face)

# Unlocked after the sunrise, beside the existing credits and well clear
# of the aircraft, the horizon and the passenger's subtitles.
func credits(ui,seconds:float) -> void:
	var shots:Dictionary=ui.game.night.album.journey
	if shots.is_empty() or seconds<2. or seconds>=41.:return
	var duration:=minf(5.2,39./shots.size())
	var elapsed:=seconds-2.
	var j:=floori(elapsed/duration)
	if j>=shots.size():return
	var id:int=shots.keys()[j]
	var shot:Dictionary=shots[id]
	var t:=elapsed-j*duration
	var appear:=smoothstep(0.,.48,t)
	var leave:=smoothstep(duration-.54,duration,t)
	var a:=appear*(1.-leave)
	var scale:Vector2=ui.size/SCREEN
	var side:=1. if id%2 else -1.
	var angle:float=side*(.035+pow(1.-appear,2.)*.08-.014*t/duration)+.046*leave
	var center:=Vector2(1483.+82.*(1.-appear)+54.*leave,279.+24.*(1.-appear)-43.*leave+8.*t/duration)
	ui.draw_set_transform(center*scale,angle,scale)
	var ink:=Color("292145",a)
	var tone:=Color(Route.TINT[id],a)
	var paper:=Rect2(-321.,-157.,642.,314.)
	var photo:=Rect2(-305.,-141.,610.,217.)
	var shadow:=Rect2(paper.position+Vector2(2.,11.),paper.size)
	for k in 4:ui.draw_rect(shadow.grow(2.+k*3.5),Color(.09,.035,.19,a*.071))
	ui.draw_rect(paper,Color("fff7eb",a))
	_fit(ui,shot.picture,photo,a)
	ui._bar(-292.,-126.,72.,37.,Color(ui.DARK,.85*a),8.)
	ui._txt("%02d"%(id+1),-256.,-99.,23,tone,ui.lean,.5)
	ui._txt(_name(id),-297.,128.,31,ink,ui.display)
	ui._txt(Book.timecode(shot.clock),87.,127.,29,ink,ui.lean,1.)
	ui._txt("%d KM/H"%shot.peak,294.,127.,27,ink,ui.lean,1.)
	ui.draw_set_transform(Vector2.ZERO,0.,scale)

func draw(ui) -> void:
	var book=ui.game.night.album
	var tone:Color=Route.TINT[slot]
	var selected:Dictionary=book.get_photo(slot,live)
	ui.draw_rect(Rect2(Vector2.ZERO,SCREEN),Color("08081a"))
	if zoom and not selected.is_empty():
		_fit(ui,selected.picture,Rect2(0.,199.,1920.,682.))
		return
	ui._mark(125.,67.)
	ui._txt("追日相册",206.,99.,45,ui.W,ui.display)
	ui._txt("LAST NIGHT   /   %02d    —    09"%book.photos.size(),461.,96.,21,tone,ui.lean)
	ui._txt("%02d   /   %s"%[slot+1,_name(slot)],1786.,99.,34,tone,ui.display,1.)
	if selected.is_empty():
		_empty(ui,tone)
	else:
		_fit(ui,selected.picture,HERO)
		var note:="本场" if live and book.race==slot else ("仅本次" if book.temporary.has(slot) else "已收录")
		ui._bar(144.,159.,135.,42.,Color(ui.DARK,.88),12.)
		ui._txt(note,209.,188.,20,tone,ui.face,.5)
	ui.draw_rect(HERO,Color(tone,.42),false,1.8)
	ui._bar(118.,755.,12.,45.,tone,9.)
	ui._txt(Route.TITLES[slot],145,794,38,ui.W,ui.display)
	if not selected.is_empty():
		var title:String=ui.game.night.GOAL[slot] if slot!=8 else "回收与反射"
		ui._txt("%s    %d / %d"%[title,selected.hits,selected.total],420.,789.,25,tone,ui.face)
		if selected.hits>=ceili(selected.total*.6):ui._txt("本次已点亮" if book.temporary.has(slot) else "星火已点亮",726.,789.,25,ui.G,ui.face)
		ui._txt(Book.timecode(selected.clock),1417.,791.,33,ui.W,ui.lean,1.)
		ui._txt("%d   KM/H"%selected.peak,1780.,791.,33,ui.W,ui.lean,1.)
	else:
		var target:int=[5,3,5,4,4,1,4,3,6][slot]
		var title:String=ui.game.night.GOAL[slot] if slot!=8 else "回收与反射"
		ui._txt("%s    %d 次点亮星火"%[title,target],420.,789.,25,tone,ui.face)
	for j in 9:
		var pos:=_slot(j)
		var shot:Dictionary=book.get_photo(j,live)
		var ink:Color=Route.TINT[j]
		if not shot.is_empty():
			_fit(ui,shot.picture,pos,.99 if j==slot else .64)
		else:_fit(ui,_cover(ui,j),pos,.67 if j==slot else .33)
		if slot==j or _hover(ui,pos):ui.draw_rect(pos.grow(3.),ink if slot==j else Color(ink,.52),false,3.)
		ui._bar(pos.position.x,pos.end.y-32.,57.,32.,Color(ui.DARK,.93),7.)
		ui._txt("%02d"%(j+1),pos.position.x+12.,pos.end.y-8.,20,ink,ui.lean)
		if not shot.is_empty() and shot.hits>=ceili(shot.total*.6):
			ui._bar(pos.end.x-22.,pos.position.y+10.,10.,19.,ui.G,5.)
	ui._bar(118.,974.,211.,53.,ui.C if _hover(ui,BACK) else ui.A)
	ui._txt("返回",145.,1010.,24,ui.DARK if _hover(ui,BACK) else ui.W,ui.face)
	ui._txt(ui.game.controls.hint("B","ESC"),297.,1009.,20,ui.DARK if _hover(ui,BACK) else ui.C,ui.lean,1.)
	var footer:="前八场收录的星火会在蚀日决战中齐射"
	if not live:footer="试玩不计纪录    ·    "+("试玩星火仅本次有效" if trial_stars else "前八场的星火会在决战中齐射")
	ui._txt(footer,365.,1009.,21,ui.M,ui.face)
	var hint:="左右切换" if ui.game.pad else "←   →   切换"
	if ui.game.controls.touch: hint="点击切换"
	if not selected.is_empty():hint+="         "+ui.game.controls.hint("A","ENTER")+"   放大"
	ui._txt(hint,1795. if live else 1217.,1007.,22,ui.W,ui.face,1.)
	if not live:
		if slot<8:
			ui._bar(FULL.position.x,FULL.position.y,FULL.size.x,FULL.size.y,ui.W if _hover(ui,FULL) else ui.A,18.)
			ui._txt("从起点跑",1281.,1007.,26,ui.DARK if _hover(ui,FULL) else ui.W,ui.display)
			ui._txt(ui.game.controls.hint("START","F"),1480.,1006.,21,ui.DARK if _hover(ui,FULL) else tone,ui.lean,1.)
		ui._bar(PLAY.position.x,PLAY.position.y,PLAY.size.x,PLAY.size.y,ui.W if _hover(ui,PLAY) else tone,18.)
		ui._txt("试玩决战" if slot==8 else "直达终段",1559.,1007.,26,ui.DARK,ui.display)
		ui._txt(ui.game.controls.hint("X","R"),1735.,1007.,24,ui.DARK,ui.lean,1.)
		ui._arrow(1763.,995.,ui.DARK,.75)
