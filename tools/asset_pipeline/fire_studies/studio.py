"""Offline OpenVDB plate making, Blender coordinates with X across and Z up.
The spatial and time axes of a volume are independent of any choice of lens.
"""

import json
from pathlib import Path

import Metal as mt
import numpy as np
from layout import frame_camera

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DATA = ROOT / ".local/pyro_studies"


class GPU:
    def __init__(self, filename):
        self.device = mt.MTLCreateSystemDefaultDevice()
        self.queue = self.device.newCommandQueue()
        self.program, err = self.device.newLibraryWithSource_options_error_(
            filename.read_text(), None, None
        )
        if not self.program:
            raise RuntimeError(str(err))
        self.pipelines = {}

    def texture(self, size, fmt=mt.MTLPixelFormatRGBA16Float):
        d = mt.MTLTextureDescriptor.new()
        d.setTextureType_(mt.MTLTextureType3D if len(size) == 3 else mt.MTLTextureType2D)
        d.setPixelFormat_(fmt)
        d.setStorageMode_(mt.MTLStorageModeShared)
        d.setUsage_(mt.MTLTextureUsageShaderRead | mt.MTLTextureUsageShaderWrite)
        d.setWidth_(int(size[-1]))
        d.setHeight_(int(size[-2]))
        d.setDepth_(int(size[0]) if len(size) == 3 else 1)
        tex = self.device.newTextureWithDescriptor_(d)
        if tex is None:
            raise MemoryError(size)
        return tex

    @staticmethod
    def upload(tex, data):
        area = mt.MTLRegionMake3D(0, 0, 0, tex.width(), tex.height(), tex.depth())
        row = tex.width() * data.dtype.itemsize * data.shape[-1]
        assert data.nbytes == row * tex.height() * tex.depth()
        tex.replaceRegion_mipmapLevel_slice_withBytes_bytesPerRow_bytesPerImage_(
            area, 0, 0, memoryview(np.ascontiguousarray(data)).cast("B"), row, row * tex.height()
        )

    @staticmethod
    def array(tex, dtype="e", components=4):
        area = mt.MTLRegionMake3D(0, 0, 0, tex.width(), tex.height(), tex.depth())
        n = (tex.depth(), tex.height(), tex.width(), components)
        a = np.empty(n if tex.textureType() == mt.MTLTextureType3D else n[1:], dtype)
        tex.getBytes_bytesPerRow_bytesPerImage_fromRegion_mipmapLevel_slice_(
            memoryview(a).cast("B"), a.strides[-3], a.strides[-3] * tex.height(), area, 0, 0
        )
        return a

    def run(self, name, params, textures, output=-1):
        if name not in self.pipelines:
            fn = self.program.newFunctionWithName_(name)
            if fn is None:
                raise KeyError(name)
            self.pipelines[name], err = self.device.newComputePipelineStateWithFunction_error_(fn, None)
            if err:
                raise RuntimeError(str(err))
        buf = self.queue.commandBuffer()
        cmd = buf.computeCommandEncoder()
        cmd.setComputePipelineState_(self.pipelines[name])
        for i, tex in enumerate(textures):
            cmd.setTexture_atIndex_(tex, i)
        b = np.asarray(params, dtype="f").tobytes()
        cmd.setBytes_length_atIndex_(b, len(b), 0)
        t = textures[output]
        threads = mt.MTLSizeMake(8, 4, 4) if t.depth() > 1 else mt.MTLSizeMake(16, 8, 1)
        cmd.dispatchThreads_threadsPerThreadgroup_(
            mt.MTLSizeMake(t.width(), t.height(), t.depth()), threads
        )
        cmd.endEncoding()
        buf.commit()
        buf.waitUntilCompleted()
        if buf.error():
            raise RuntimeError(str(buf.error()))


class Bake:
    def __init__(self, case):
        self.path = DATA / case
        self.settings = json.loads((self.path / "sim.json").read_text())
        self.kind = self.settings["case"]
        s = self.settings
        self.bounds = np.array(s["dimensions"])
        self.pitch = max(self.bounds) / s["resolution"]
        self.origin = np.array([-0.5 * self.bounds[0], -0.5 * self.bounds[1], s["bottom"]])
        self.size = tuple(np.rint(self.bounds / self.pitch).astype(int))
        self.frames = s["frames"]

    def read(self, k, motion=True):
        import openvdb

        file = self.path / "data" / f"fluid_data_{k:04d}.vdb"
        size = self.size
        colours = np.zeros((*size, 4), "e")
        channel = np.empty(size, "f")
        for i, key in enumerate(("flame", "temperature", "density")):
            openvdb.read(str(file), key).copyToArray(channel)
            colours[..., i] = channel
        if not motion:
            return colours, None
        v = np.zeros((*size, 3), "f")
        openvdb.read(str(file), "velocity").copyToArray(v)
        # Displacement per presented frame, expressed as a fraction of the domain.
        v *= np.float32(self.settings["rate"] / self.settings["fps"]) / np.array(size, "f")
        flow = np.zeros_like(colours)
        flow[..., :3] = v
        return colours, flow


def lens(eye, target, width, dimensions):
    eye, target = np.array(eye), np.array(target)

    def unit(v):
        return v / np.linalg.norm(v)

    axis = unit(target - eye)
    right = unit(np.cross(axis, (0, 0, 1)))
    up = np.cross(right, axis)
    hf = 0.5 * width / np.linalg.norm(target - eye)
    return [*eye, 0, *axis, 0, *(right * hf), 0, *(up * hf * dimensions[0] / dimensions[1]), 0]


class Inspect:
    def __init__(self, source, res, window=None):
        self.gpu = GPU(HERE / "furnace.metal")
        self.tex = self.gpu.texture(source.size)
        self.source = source
        self.window = window
        self.res = res
        self.result = self.gpu.texture(res)

    def plate(self, field=None, side=False, clay=True, gain=1.0, tex=None, view=None):
        s = self.source
        if field is not None:
            self.gpu.upload(self.tex, field)
        if view is None:
            view = frame_camera(s.kind, side)
        params = lens(*view, self.res)
        if self.window is not None:
            # Exact sub-frustum of the same full-resolution camera, never a 2D zoom.
            x, y, width, height = self.window
            h, w = self.res
            if x < 0 or y < 0 or x + w > width or y + h > height:
                raise ValueError(self.window)
            vectors = np.reshape(lens(*view, (height, width)), (4, 4))
            vectors[1] += vectors[2] * ((2 * x + w) / width - 1) - vectors[3] * (
                (2 * y + h) / height - 1
            )
            vectors[2] *= w / width
            vectors[3] *= h / height
            params = vectors.ravel().tolist()
        params += [*s.origin, s.pitch, *s.bounds, gain, float(clay), 0, 0, 0]
        self.gpu.run("study", params, [tex if tex is not None else self.tex, self.result])
        return self.gpu.array(self.result).astype("f")
