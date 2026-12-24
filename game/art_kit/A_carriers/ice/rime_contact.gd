extends RefCounted
## Project material-local contacts, not world fog density. Opposite sides
## share neither texels nor incoming direction. One atlas per receiver.
const ShaderAsset = preload("res://art_kit/B_media/ice/rime_contact.gdshader")
const Grain = preload("res://art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png")
const Scatter = preload("res://art_kit/B_media/ice/textures/ice_frost_scatter_cracks_v2_6.png")
const N := 24
var paint := ShaderMaterial.new()
var revision := -1
var atlas := Image.create(N*6,N,false,Image.FORMAT_RGBAF)
var texture := ImageTexture.create_from_image(atlas)


func bind(body: Node3D, frame: Transform3D, half: Vector3) -> void:
	paint.shader = ShaderAsset
	paint.set_shader_parameter("receiver",frame.affine_inverse())
	paint.set_shader_parameter("half_size",half)
	paint.set_shader_parameter("grain",Grain)
	paint.set_shader_parameter("scatter",Scatter)
	paint.set_shader_parameter("deposit",texture)
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		mesh.material_overlay = paint


func read_surface(face: Dictionary, clay: bool) -> void:
	var surface: Dictionary = face.surface
	paint.set_shader_parameter("clay",clay)
	if surface.revision==revision: return
	revision = surface.revision
	paint.set_shader_parameter("trace",float(surface.get("dry_frost_coverage",0.)))
	var half: Vector3 = face.half
	atlas.fill(Color(0,0,0,0))
	for cell in surface.contacts.values():
		var axis: int = cell.normal.abs().max_axis_index()
		var u := (axis+1)%3
		var v := (axis+2)%3
		var uv := Vector2(cell.at[u],cell.at[v])
		var extent := Vector2(half[u],half[v])
		var offset := (axis*2+int(cell.normal[axis]>0))*N
		var dir := Vector2(cell.direction[u],cell.direction[v]).normalized()
		var rad := maxf(.048,cell.radius)
		var lower := Vector2i(((uv-Vector2.ONE*rad)/extent+Vector2.ONE)*(.5*N)).clamp(Vector2i.ZERO,Vector2i.ONE*(N-1))
		var upper := Vector2i(((uv+Vector2.ONE*rad)/extent+Vector2.ONE)*(.5*N)).clamp(Vector2i.ZERO,Vector2i.ONE*(N-1))
		var factor := 3./(PI*rad*rad*1.e6)
		for y in range(lower.y,upper.y+1):
			for x in range(lower.x,upper.x+1):
				var p := (Vector2(x+.5,y+.5)*(2./N)-Vector2.ONE)*extent
				var k := 1.-p.distance_squared_to(uv)/(rad*rad)
				if k<=0.: continue
				var add := k*k*factor
				var old := atlas.get_pixel(offset+x,y)
				# Signed tangent deviation from the face's vertical.
				old.r += add*cell.film
				old.g += add*cell.ice
				old.b += add*cell.rime
				old.a += add*cell.rime*dir.y
				atlas.set_pixel(offset+x,y,old)
	texture.update(atlas)
