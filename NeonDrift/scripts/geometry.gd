extends RefCounted
## Batched flat-shaded shells. Alpha stores the material channel.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var coords := PackedVector2Array()

func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color, kind := 0,
		u := Vector2.ZERO, v := Vector2.RIGHT, w := Vector2.ONE) -> void:
	var normal := (b - a).cross(c - a).normalized()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	color.a = float(kind) / 3.0
	for i in 3:
		normals.append(normal)
		colors.append(color)
	coords.append(u)
	coords.append(v)
	coords.append(w)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind := 0) -> void:
	triangle(a, b, c, color, kind)
	triangle(a, c, d, color, kind, Vector2.ZERO, Vector2.ONE, Vector2.DOWN)

func box(p: Vector3, size: Vector3, color: Color, kind := 0, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	quad(p-x-y+z, p+x-y+z, p+x+y+z, p-x+y+z, color, kind)
	quad(p+x-y-z, p-x-y-z, p-x+y-z, p+x+y-z, color, kind)
	quad(p+x-y+z, p+x-y-z, p+x+y-z, p+x+y+z, color, kind)
	quad(p-x-y-z, p-x-y+z, p-x+y+z, p-x+y-z, color, kind)
	quad(p-x+y+z, p+x+y+z, p+x+y-z, p-x+y-z, color, kind)
	quad(p+x-y+z, p-x-y+z, p-x-y-z, p+x-y-z, color, kind)

# Octagonal extrusion with stepped rims, within the original box bounds.
func casing(p: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var h := size*.5
	var r := minf(h.x,h.y)*.32
	var lip := minf(r*.34,h.z*.4)
	var prev := PackedVector3Array()
	for j in 4:
		var cut := lip if j==0 or j==3 else 0.
		var x := h.x-cut
		var y := h.y-cut
		var z := [-h.z,-h.z+lip,h.z-lip,h.z][j] as float
		var pts := PackedVector3Array()
		for q: Vector2 in [Vector2(x-r,y),Vector2(-x+r,y),Vector2(-x,y-r),Vector2(-x,-y+r),
				Vector2(-x+r,-y),Vector2(x-r,-y),Vector2(x,-y+r),Vector2(x,y-r)]:
			pts.append(p+basis*Vector3(q.x,q.y,z))
		for k in 8:
			var l := (k+1)%8
			if j>0: quad(prev[k],prev[l],pts[l],pts[k],color)
			if j==0: triangle(p-basis.z*h.z,pts[l],pts[k],color)
			if j==3: triangle(p+basis.z*h.z,pts[k],pts[l],color)
		prev=pts

func beam(a: Vector3, b: Vector3, width: float, color: Color, kind := 1, depth := 0.0) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.BACK if absf(axis.z) < 0.95 else Vector3.UP).normalized()
	box((a+b)*0.5, Vector3(width, depth if depth > 0.0 else width, a.distance_to(b)),
		color, kind, Basis(x, axis.cross(x), axis))

func mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = coords
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, material)
	return result

## WebGL uses vertex data for the fixed span and route of each road mesh.
static func road_surface(shape: Mesh, span: Vector2) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in shape.get_surface_count():
		var arrays := shape.surface_get_arrays(surface)
		var uv := PackedVector2Array()
		uv.resize(arrays[Mesh.ARRAY_VERTEX].size())
		uv.fill(span)
		arrays[Mesh.ARRAY_TEX_UV2] = uv
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(surface,shape.surface_get_material(surface))
	return result

static func place(parent: Node, label: String, shape: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func paint(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	if shader==preload("res://shaders/paint.gdshader"):
		material.set_shader_parameter("surface_map",preload("res://assets/fleet/binder.png"))
	return material
