## Convert the baked atlas into lossless interchange plates and mipmapped
## runtime resources in the selected local dressing. No project import pass.
extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("给出本次烘焙的目录")
		quit(2)
		return
	for folder in args:
		var doc = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("atlas.json")))
		if not doc:
			quit(3)
			return
		for label: String in doc.files:
			var filename := folder.path_join(str(doc.files[label]))
			var output := folder.path_join(label)
			var width := int(doc.size)
			var rgb := FileAccess.get_file_as_bytes(filename)
			if rgb.size() != width * width * 3:
				printerr("图集长度不符 ", filename)
				quit(4)
				return
			var image := Image.create_from_data(width,width,false,Image.FORMAT_RGB8,rgb)
			if image.save_png(output + ".png") != OK:
				quit(5)
				return
			if not doc.colour or label not in ["Woven","Mask","Ground"]:
				continue
			if label=="Mask" and doc.has("weave"):
				var packed:=FileAccess.get_file_as_bytes(folder.path_join(str(doc.weave)))
				if packed.size()!=width*width*4:
					printerr("挑丝通道有误 ", folder)
					quit(5)
					return
				image=Image.create_from_data(width,width,false,Image.FORMAT_RGBA8,packed)
			var pigment := label == "Ground"
			var kind := Image.COMPRESS_SOURCE_SRGB if pigment else Image.COMPRESS_SOURCE_GENERIC
			image.generate_mipmaps()
			var result := image.compress(Image.COMPRESS_BPTC,kind,Image.ASTC_FORMAT_4x4)
			if result != OK or not image.is_compressed() or not image.has_mipmaps():
				printerr("贴图压缩不可用 ", label, " ", result)
				quit(6)
				return
			if image.get_format()!=Image.FORMAT_BPTC_RGBA:
				printerr("预期 BC7 ", label)
				quit(7)
				return
			# No rendering device is needed to make this local dressing.
			var stream := FileAccess.open(output + ".bc7",FileAccess.WRITE)
			if not stream or not stream.store_buffer(image.get_data()):
				printerr("未能保存 ", label)
				quit(8)
				return
			stream.close()
			print(label,"  ",image.get_format(),"  ",image.get_data_size())
	quit()

