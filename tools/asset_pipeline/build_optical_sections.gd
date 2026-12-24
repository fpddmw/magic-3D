extends SceneTree
## Pack three editable, greyscale plates as *linear* coverage, not albedo.
## Run with Godot --headless --path game --script ../tools/asset_pipeline/build_optical_sections.gd
const ART := "res://art_kit/B_media/optical/"


func _initialize() -> void:
	for name in ["round", "edge", "barb"]:
		var source := Image.new()
		var svg := FileAccess.get_file_as_string(ART + "masters/" + name + ".svg")
		if source.load_svg_from_string(svg, 2.) != OK or source.get_height() % 3 != 0:
			push_error("Cannot rasterize " + name)
			quit(1)
			return
		source.convert(Image.FORMAT_L8)
		var width := source.get_width()
		var rows := source.get_height() / 3
		var channels := source.get_data()
		# The fourth channel gives the crest's transverse position. It is
		# derived from the ink, not a constant tuned for each drawing.
		var pixels := PackedByteArray()
		pixels.resize(width * rows * 4)
		for x in width:
			var weight := 0.
			var moment := 0.
			for y in rows:
				var g := channels[width * (rows+y) + x] / 255.
				var peak := pow(g, 10.)
				weight += peak
				moment += (y + .5) * peak
			var y0 := moment / (rows * weight) if weight > .0 else .5
			for y in rows:
				var i := y * width + x
				for plane in 3:
					pixels[4 * i + plane] = channels[plane * width * rows + i]
				pixels[4 * i + 3] = roundi(255. * y0) if name != "barb" else 255
		var mask := Image.create_from_data(width, rows, false, Image.FORMAT_RGBA8, pixels)
		mask.resize(width / 2, rows / 2, Image.INTERPOLATE_BILINEAR)
		if mask.save_png(ART + name + ".png") != OK:
			quit(1)
			return
	quit()
