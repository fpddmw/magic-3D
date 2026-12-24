extends SceneTree
## Offline material press. Store linear data as a full BC7 mip chain in the chosen edition.

func _init() -> void:
	for name in OS.get_cmdline_user_args():
		var image := Image.load_from_file(name)
		if not image or image.is_empty():
			printerr("缺少材料源图 ",name)
			quit(2)
			return
		image.convert(Image.FORMAT_RGBA8)
		if image.generate_mipmaps()!=OK or image.compress(Image.COMPRESS_BPTC,Image.COMPRESS_SOURCE_GENERIC)!=OK or image.get_format()!=Image.FORMAT_BPTC_RGBA:
			printerr("设备未能封装 BPTC ",name)
			quit(3)
			return
		var file := FileAccess.open(name.get_basename()+".bc7",FileAccess.WRITE)
		if not file or not file.store_buffer(image.get_data()):
			printerr("无法保存材料 ",name)
			quit(4)
			return
		file.close()
	quit()
