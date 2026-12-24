extends SceneTree
## Convert original packed panels into GPU-native BC3 mip chains.
func _initialize():
	var folder:=OS.get_cmdline_user_args()[0]
	var path:=folder.path_join("motion.json")
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	for item in doc.extra.finish.atlas.values():
		var stem:=folder.path_join("paint").path_join(item.file)
		var image:=Image.load_from_file(stem+".png")
		if image==null or image.generate_mipmaps()!=OK or image.compress(Image.COMPRESS_S3TC,Image.COMPRESS_SOURCE_GENERIC)!=OK:
			push_error("无法生成 "+stem)
			quit(1)
			return
		var file:=FileAccess.open(stem+".bc",FileAccess.WRITE)
		file.store_buffer(image.get_data())
		file.close()
		item.gpu=image.get_format()
		item.sha256=FileAccess.get_sha256(stem+".bc")
	var manifest:=FileAccess.open(folder.path_join("paint/index.json"),FileAccess.WRITE)
	manifest.store_string(JSON.stringify({"atlas":doc.extra.finish.atlas,"body":doc.sha256,"locks":FileAccess.get_sha256(folder.path_join("locks.glb"))},"",false,true))
	manifest.close()
	quit()
