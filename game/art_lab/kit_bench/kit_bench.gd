extends Node3D

const BakedMasonry = preload("res://art_lab/kit_bench/baked_masonry.gd")
const BRAZIER = preload("res://art_kit/media/thermal/ThermalBrazier.tscn")
const DIR := "res://art_lab/kit_bench/"
const DUST_RADII := Vector3(4.1, 2.5, 3.05)
# The projected bounding box is rounded to whole froxels by the renderer.
const DUST_BOUND_PADDING := 0.4
@onready var rig = $StyleLightRig
@onready var camera_rig = $StyleCameraRig
var layout := ""
var masonry: Node3D
var gi: LightmapGI
var burner: Node3D
var breach_dust: FogVolume
var dust_view := Basis()

func _ready() -> void:
	rig.moonlight.look_at_from_position(Vector3(3.3,5,-7.6),Vector3.ZERO,Vector3.UP)
	rig.moonlight.light_bake_mode = Light3D.BAKE_DYNAMIC
	rig.moonlight.light_energy = 4.15
	# In the open-sided model room the ambient medium is dark. The pale dust in
	# the vault aperture supplies local scatter; both use the shared full froxel grid.
	var air: Environment=rig.world_environment.environment
	air.volumetric_fog_albedo=Color("#47565c")
	air.volumetric_fog_emission=Color.BLACK
	air.volumetric_fog_ambient_inject=.32
	air.volumetric_fog_sky_affect=.21
	air.fog_sky_affect=.28
	breach_dust = FogVolume.new()
	breach_dust.name = "VaultDust"
	breach_dust.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	var dust := ShaderMaterial.new()
	dust.shader = preload("res://art_lab/kit_bench/vault_dust.gdshader")
	dust.set_shader_parameter("dust_color", Color("#9eabb2"))
	dust.set_shader_parameter("radii", DUST_RADII)
	breach_dust.material = dust
	breach_dust.size = 2.0 * (DUST_RADII + Vector3.ONE * DUST_BOUND_PADDING)
	add_child(breach_dust)
	_update_dust_bounds()
	show_layout("A")

func _process(_delta: float) -> void:
	_update_dust_bounds()

func _update_dust_bounds() -> void:
	var view: Basis = camera_rig.camera.global_basis.orthonormalized()
	if view.is_equal_approx(dust_view):
		return
	# Bound the same world-space ellipsoid in camera axes to limit empty
	# dispatch cells. The support radius along each axis is |axis * radii|.
	dust_view = view
	breach_dust.global_basis = view
	breach_dust.size = 2.0 * (Vector3(
		(view.x * DUST_RADII).length(),
		(view.y * DUST_RADII).length(),
		(view.z * DUST_RADII).length()
	) + Vector3.ONE * DUST_BOUND_PADDING)

func show_layout(key: String) -> void:
	if key not in ["A","B"] or key == layout:
		return
	if gi:
		gi.free()
	if burner:
		burner.free()
	if masonry:
		masonry.free()
	layout = key
	breach_dust.position = Vector3(0.7,2.25,-2.2) if key=="A" else Vector3(2.2,2.15,-1.6)
	masonry = load(DIR+"Layout"+key+".tscn").instantiate()
	masonry.name = "Masonry"
	add_child(masonry)
	gi = LightmapGI.new()
	gi.name = "LightmapGI"
	add_child(gi)
	var atlas := DIR+"lightmaps/layout_"+key.to_lower()+".lmbake"
	if ResourceLoader.exists(atlas):
		gi.light_data = BakedMasonry.bind(gi, masonry, load(atlas))
	burner = BRAZIER.instantiate()
	add_child(burner)
	var altar := masonry.find_child("stone_plinth_altar_*",false,false) as Node3D
	burner.position = altar.position + Vector3.UP * 1.03
	burner.set_intensity(.90)

func set_atmosphere(enabled: bool) -> void:
	var env: Environment = rig.world_environment.environment
	breach_dust.visible = enabled
	env.fog_enabled = enabled
	env.volumetric_fog_enabled = enabled
	if enabled and not burner.is_inside_tree():
		add_child(burner)
	elif not enabled and burner.is_inside_tree():
		remove_child(burner)

func _exit_tree() -> void:
	if is_instance_valid(burner) and not burner.is_inside_tree():
		burner.free()

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_A: show_layout("A")
		if e.keycode == KEY_B: show_layout("B")
