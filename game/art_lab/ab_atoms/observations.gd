extends RefCounted

# Render the entry frame without advancing physics, particles or the art clock.
static func still(viewport: Viewport) -> Image:
	RenderingServer.force_draw(false, 0.)
	var img := viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img
