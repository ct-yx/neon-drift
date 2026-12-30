extends Node3D
const Geo=preload("res://scripts/geometry.gd")
# Each fragment rotates about its own centre of mass in the moving track frame.
# Relay cars have no scoring slot. Match the pooled fragments to the actual hull.
const MODELS := {
	preload("res://assets/fleet/racer.res"):preload("res://assets/fleet/racer_parts.scn"),
	preload("res://assets/fleet/patrol.res"):preload("res://assets/fleet/patrol_parts.scn"),
	preload("res://assets/fleet/meridian.res"):preload("res://assets/fleet/meridian_parts.scn"),
	preload("res://assets/fleet/volt.res"):preload("res://assets/fleet/volt_parts.scn"),
	preload("res://assets/fleet/kestrel.res"):preload("res://assets/fleet/kestrel_parts.scn"),
	preload("res://assets/fleet/swift.res"):preload("res://assets/fleet/swift_parts.scn"),
	preload("res://assets/fleet/vesper.res"):preload("res://assets/fleet/vesper_parts.scn"),
}
const LIFE := .64
var age := LIFE
var origin_x := 0.
var height := 0.
var lead := 0.
var lag := 0.
var side := 0.
var style := &""
var pieces:Node3D
var variants:={}
var flash:=OmniLight3D.new()

var art: RefCounted

func setup(traffic_art: RefCounted) -> void:
	art = traffic_art
	for kind in [&"wall",&"hauler",&"laser"]:
		var cloud:=Node3D.new()
		add_child(cloud)
		cloud.hide()
		variants[kind]=cloud
		var phase:=1.7 if kind==&"hauler" else (3.4 if kind==&"laser" else 0.)
		for i in 28:
			var spin:=Vector3(sin(i*2.4+phase),cos(i*3.6+phase),sin(i*1.7+.3+phase)).normalized()
			var pivot:=Vector3((1. if i%2 else -1.)*(.27+.96*absf(spin.x)),spin.y*.94,spin.z*.57)
			var part:=Geo.place(cloud,"Shard%d"%i,_shard(kind,i,pivot,art.enamel))
			part.set_meta("pivot",pivot)
			part.set_meta("spin",spin)
	for hull in MODELS:
		var model:Node3D=MODELS[hull].instantiate()
		add_child(model)
		model.hide()
		var j:=0
		for part:MeshInstance3D in model.get_children():
			part.material_override=art.fleet
			part.set_meta("pivot",part.mesh.get_aabb().get_center())
			part.set_meta("spin",Vector3(sin(j*2.4),cos(j*3.6),sin(j*1.7+.3)).normalized())
			j+=1
		variants[hull]=model
	flash.light_color=Color("ff8731")
	flash.omni_range=6.5
	flash.light_specular=.45
	add_child(flash)
	hide()

# Thick torn plates with a luminous cut edge. The small splinters lead the fan.
func _shard(kind:StringName,i:int,p:Vector3,paint:Material) -> Mesh:
	var g:=Geo.new()
	var beam:=kind==&"laser"
	var size:float=(.94 if i<8 else (.53 if i<16 else .24))*(1.+.25*sin(i*4.1))
	var w:=size*(.41 if beam else .71)
	var h:=size*(.69 if kind==&"hauler" else .46)
	var z:=Vector3.BACK*size*(.07 if beam else .19)
	var a:=p+Vector3(-w,-h,0.)
	var b:=p+Vector3(w,-h*.44,0.)
	var c:=p+Vector3(w*sin(i*3.7),h,0.)
	var edge:=Color("ff255f") if beam else (Color("42ddff") if kind==&"hauler" else Color("ff631c"))
	var body:=Color("ff124c") if beam else (Color("414260") if i%3 else Color("d2c8e2"))
	g.triangle(a+z,b+z,c+z,body,1 if beam else 0)
	g.triangle(c-z,b-z,a-z,body)
	g.quad(a-z,b-z,b+z,a+z,Color("252339"))
	g.quad(b-z,c-z,c+z,b+z,edge,2)
	g.quad(c-z,a-z,a+z,c+z,Color("74819f"))
	g.beam(b+z,c+z,.055*size,edge,2)
	return g.mesh(paint)

func launch(actor,station:float,direction:float,mode:StringName) -> void:
	if pieces: pieces.hide()
	var obstacle:=variants.has(actor.kind)
	pieces=variants[actor.kind] if obstacle else variants[actor.shell.mesh]
	pieces.show()
	if not obstacle:
		for part:MeshInstance3D in pieces.get_children():
			art.paint_livery(part,actor.livery)
	style=mode
	flash.light_color=Color("4adfff") if style==&"slam" else (Color("ffca5e") if style==&"ram" else Color("ff8030"))
	origin_x=actor.x
	height=1.04+actor.deck+actor.air
	lead=actor.s-station
	if obstacle:
		lead=clampf(lead,1.8,3.6)
		flash.light_color=Color("ff285c") if actor.kind==&"laser" else Color("ffab56")
	lag=21. if style==&"ram" else 8.
	side=direction
	age=0.
	show()

func advance(course,station:float,dt:float) -> void:
	if not visible:return
	age+=dt
	if age>=LIFE:
		hide()
		return
	# Fragments carry forward momentum but fall behind the craft. Dissolve
	# before the chase camera reaches the debris, including rear-quarter hits.
	var gap:=lead-lag*age-46.*age*age
	transform=course.frame(station+gap,origin_x).translated_local(Vector3.UP*height)
	flash.light_energy=(12. if style==&"ram" else 6.)*(1.-smoothstep(.02,.16,age))
	var j:=0
	for part:MeshInstance3D in pieces.get_children():
		var pivot:Vector3=part.get_meta("pivot")
		var spin:Vector3=part.get_meta("spin")
		var outward:=signf(pivot.x) if absf(pivot.x)>.1 else (1. if j%2 else -1.)
		var v:=Vector3(outward*(6.+absf(spin.x)*9.),4.+spin.y*6.,pivot.z*4.)
		if style==&"ram":
			v.x=outward*(15.+absf(spin.x)*9.+(8. if j>=16 else 0.))
			v.y=6.+spin.y*9.
			v.z+=5.+spin.z*8.
		elif style==&"slam":
			v.y=9.+absf(spin.y)*7.
			v.z*=1.8
		else:
			v.x=v.x*.48+side*16.
			v.y+=3.
		var pos:=pivot+v*age-Vector3.UP*23.*age*age
		var floor_y:=.18-height
		if pos.y<floor_y: pos.y=floor_y+(floor_y-pos.y)*.24
		var rot:=Basis(spin,age*(6.+j*.86))
		part.transform=Transform3D(rot,pos-rot*pivot)
		part.transparency=maxf(smoothstep(.33,LIFE,age),smoothstep(5.,10.,-gap+pos.z))
		j+=1
