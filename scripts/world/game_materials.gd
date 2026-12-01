class_name GameMaterials
extends RefCounted
## Shared placeholder materials.


## Low-res noise texture, nearest filtered and world-triplanar so every surface
## shares texel density with no UV work. Placeholder for hand-painted tiles.
static func noise_material(dark: Color, light: Color, frequency: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = frequency
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, light)
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.125
	mat.roughness = 1.0
	return mat
