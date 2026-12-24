"""A session-local Blender start screen. No service, background indexer or automatic character load."""

import json
from pathlib import Path
from uuid import uuid4

import bpy
from bpy_extras.io_utils import ImportHelper

from . import bases, history
from .files import load_recipe
from .rig import CHARACTERS, WORK

LAST = WORK / "last.json"
ARCHIVES = [
    ("C1 · 旧版单稿", WORK / "r02/desk.html"),
    ("历史试件 · 并排", WORK / "faces/desk.html"),
    ("工具 1 · 版本记录", WORK / "studies/tool-1/history.html"),
]
MOTION_SAMPLE = [
    "--pose",
    "probe",
    "--frame",
    "6",
    "--set",
    "step=32",
    "--set",
    "hem=490",
    "--show",
    "guide",
    "rod",
    "cape",
    "sleeve",
    "skirt",
]
FIGURE = {"body": "MPFB  /  通用人体", "motion": "裁片与动作"}
TRIAL = WORK / "studies/production"
FITTING = [
    ("异网接颈 · 原片", TRIAL / "port-pair/desk.html"),
    ("试穿 · 全程接触", TRIAL / "sewing/desk.html"),
    ("试片 · 展开图", TRIAL / "sewing/paper.svg"),
]
BODY_REVIEWS = [
    ("全身 · 版本对照", WORK / "studies/bench-body/history.html"),
    ("动作 · 逐帧接触", WORK / "studies/bench-motion/desk.html"),
    ("裁片 · 平面与配对", WORK / "studies/bench-motion/paper.svg"),
]
REVIEWS = [
    ("MPFB · 版本对照", WORK / "studies/bench-mpfb/history.html"),
    ("GNM · 版本对照", WORK / "studies/bench-gnm/history.html"),
    ("双底网 · 360° 转台", WORK / "inspections/turntable.mp4"),
]
_main = None
_pending = None


def character_project(path):
    """Only the selected file location determines the namespace, never a path inside a .blend."""
    if not path:
        return None
    root = CHARACTERS.resolve()
    target = Path(path).expanduser().resolve()
    if root not in target.parents:
        return None
    return root / target.relative_to(root).parts[0]


def continuation(path, scene):
    """Reopen a working save in place without ever selecting it as the write target."""
    path = Path(path).expanduser().resolve()
    project = path.parent
    if project.parent.name == "working":
        project = project.parent.parent
    # Moving a standalone .blend out of its project deliberately breaks its ancestry.
    if not scene.get("os_project") or Path(scene["os_project"]).resolve() != project:
        return None, None
    version = scene.get("os_revision")
    if not version:
        return project, None
    folder, rec = history.checked(project / "versions" / history.valid_id(version))
    if rec["key"] != json.loads(scene["os_review"])["key"]:
        raise ValueError("工作副本的父版已变，请手动打开该版本")
    return project, folder


def pointer_for(scope):
    return CHARACTERS / "last.json" if scope == "character" else LAST


def remember(scene, folder, *, working=False):
    """Remember only the explicit interactive choice, never the newest folder on disk."""
    if bpy.app.background:
        return
    project = Path(scene["os_project"])
    version = scene["os_revision"]
    pointer = (
        project / "versions" / version if version and not working else Path(folder) / "edit.blend"
    )
    dest = pointer_for("character" if character_project(project) else "tool")
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.parent / (".last-" + uuid4().hex + ".json")
    data = {"project": str(project), "path": str(pointer), "base": scene.get("os_base", "c1")}
    if pointer.suffix == ".blend":
        data.update(title=scene.os_edit.title, version="未登记", parent=version or "无")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    tmp.replace(dest)


def describe(path):
    path = Path(path).expanduser().resolve()
    if path.is_dir() or path.name == history.RECORD or (path.parent / history.RECORD).exists():
        folder, rec = history.checked(path)
        src = rec["source"]
        problems = history.audit(folder, rec)
        parent = src["parent"]
        state = rec["state"]
        key = bases.identify(src["identity"]["profile"])
        label = "恢复草稿" if state == "draft" else "从此版另开"
        return {
            "title": src["name"],
            "source": bases.CATALOG[key],
            "state": history.STATUS[state],
            "version": folder.name,
            "parent": parent["id"] if parent else "无",
            "note": problems[0] if problems else (rec["notes"]["reason"] or "所需图与说明已齐"),
            "argv": ["open", str(folder)],
            "action": label,
            "project": folder.parent.parent.name,
        }
    if path.suffix != ".blend" or not path.is_file():
        raise ValueError("找不到上次工作副本，可手动指定版本")
    study = (
        load_recipe(path.parent / "study.json") if (path.parent / "study.json").is_file() else {}
    )
    project = path.parent.parent.parent if path.parent.parent.name == "working" else path.parent
    return {
        "title": study.get("name", "未收回的手雕副本"),
        "source": bases.CATALOG[bases.identify(study["profile"])] if study else "从原工程读取",
        "version": "见工作副本",
        "parent": "见工程",
        "state": "工作副本",
        "action": "继续副本",
        "project": project.name,
        "note": "从上次保存的 .blend 另开，不覆盖原件",
        "argv": ["open", "--source", str(path)],
    }


def recent(scope="tool"):
    last = pointer_for(scope)
    if last.is_file():
        try:
            record = load_recipe(last)
            path = record["path"]
            if bool(character_project(path)) != (scope == "character"):
                raise ValueError("请选择当前分类下的工程")
            result = describe(path)
            if result["state"] == "工作副本":
                for k in ("title", "parent", "version"):
                    if record.get(k):
                        result[k] = record[k]
            return result, None
        except (OSError, KeyError, TypeError, ValueError) as exc:
            return None, str(exc)
    return None, None


class OS_OT_choose(bpy.types.Operator, ImportHelper):
    bl_idname = "old_sea.choose"
    bl_label = "打开指定工程"
    filter_glob: bpy.props.StringProperty(default="*.blend;*.json", options={"HIDDEN"})
    layered: bpy.props.BoolProperty(name="在分层整身中另开", default=False)
    skin: bpy.props.StringProperty(name="外部身体对象名", description="只有一个 Multires 时可留空")

    def draw(self, context):
        self.layout.prop(self, "layered")
        if self.layered:
            self.layout.prop(self, "skin")

    def execute(self, context):
        global _pending
        p = Path(self.filepath)
        try:
            if p.is_dir() or p.name == history.RECORD or (p.parent / history.RECORD).exists():
                _pending = describe(p)["argv"]
            elif p.suffix == ".blend":
                _pending = ["open", "--source", str(p)]
                if self.layered:
                    _pending += ["--editable"]
                    if self.skin.strip():
                        _pending += ["--skin", self.skin.strip()]
            else:
                doc = load_recipe(p)
                if not doc.get("profile"):
                    raise ValueError("请选择有底网标识的完整方案")
                bases.identify(doc["profile"])
                _pending = ["open", str(p)]
        except (OSError, KeyError, ValueError, TypeError) as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        return {"FINISHED"}


class OS_OT_project(bpy.types.Operator):
    bl_idname = "old_sea.project"
    bl_label = "独立人物工程"
    base: bpy.props.StringProperty()
    motion: bpy.props.BoolProperty(default=False)
    variant: bpy.props.StringProperty(default="")
    title: bpy.props.StringProperty(name="工程名", maxlen=64, default="")

    def invoke(self, context, event):
        return context.window_manager.invoke_props_dialog(self, width=380)

    def draw(self, context):
        self.layout.label(text=bases.CATALOG[self.base] + "   /   .local/old_sea_characters/")
        self.layout.prop(self, "title")

    def execute(self, context):
        global _pending
        try:
            title = history.valid_id(self.title.strip())
            path = CHARACTERS / title
            if path.exists():
                raise ValueError("工程名已用，请打开原工程或另选名称")
            _pending = ["open", "--base", self.base, "--name", title, "--project", str(path)]
            if self.motion:
                _pending.extend(MOTION_SAMPLE)
            if self.variant == "hm08":
                _pending += ["--editable", "--levels", "2"]
            elif self.variant:
                _pending += ["--variant", self.variant]
        except ValueError as exc:
            self.report({"ERROR"}, str(exc))
            return {"CANCELLED"}
        return {"FINISHED"}


class OS_OT_home(bpy.types.Operator):
    bl_idname = "old_sea.home"
    bl_label = "旧海 · 造型工作台"
    bl_options = {"INTERNAL"}  # noqa: RUF012 - Blender operator flags

    def invoke(self, context, event):
        import blf

        self.area = context.area
        self.mx = self.my = -1
        self.error = ""
        self.focus = ""
        self.recent, self.problem = recent()
        self.scope = "tool"
        self.figure = False
        self.actions = []
        self.font = 0
        for path in (
            "/System/Library/Fonts/STHeiti Light.ttc",
            "/System/Library/Fonts/PingFang.ttc",
        ):
            if Path(path).is_file():
                idx = blf.load(path)
                if idx >= 0:
                    self.font = idx
                    break
        self.images = {}
        for key in (*bases.NATIVE, *FIGURE):
            path = bases.ROOT / "review/previews" / (key + ".jpg")
            if path.is_file():
                self.images[key] = bpy.data.images.load(str(path), check_existing=False)
        self._handler = bpy.types.SpaceView3D.draw_handler_add(
            self.draw_home, (), "WINDOW", "POST_PIXEL"
        )
        self._timer = context.window_manager.event_timer_add(0.15, window=context.window)
        context.window_manager.modal_handler_add(self)
        return {"RUNNING_MODAL"}

    def draw_home(self):
        ctx = bpy.context
        if ctx.area != self.area:
            return
        import blf
        import gpu
        from gpu_extras.batch import batch_for_shader
        from gpu_extras.presets import draw_texture_2d

        w, h = ctx.region.width, ctx.region.height
        s = min(w / 1000, h / 702, max(1.0, ctx.preferences.system.ui_scale) * 1.15)
        left = (w - 932 * s) / 2
        top = h - (h - 652 * s) / 2
        font = self.font
        text = (0.92, 0.93, 0.89, 1)
        gold = (0.88, 0.78, 0.57, 1)
        secondary = (0.66, 0.73, 0.73, 1)
        faint = (0.43, 0.53, 0.55, 1)
        line = (0.22, 0.30, 0.32, 1)
        bg = (0.072, 0.105, 0.117, 1)
        panel = (0.101, 0.145, 0.159, 1)
        active = (0.19, 0.26, 0.27, 1)
        shader = gpu.shader.from_builtin("UNIFORM_COLOR")
        self.actions = []

        def fill(x, y, width, height, color):
            x0 = left + s * x
            y0 = top - s * y
            x1, y1 = x0 + s * width, y0 - s * height
            vertices = [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]
            geom = batch_for_shader(
                shader, "TRIS", {"pos": vertices}, indices=[(0, 1, 2), (2, 3, 0)]
            )
            shader.bind()
            shader.uniform_float("color", color)
            geom.draw(shader)

        def label(x, y, t, size=14, color=text, max_w=0):
            blf.size(font, max(9, round(size * s)))
            t = str(t).replace("\n", " ")
            if max_w and blf.dimensions(font, t)[0] > max_w * s:
                while t and blf.dimensions(font, t + "…")[0] > max_w * s:
                    t = t[:-1]
                t += "…"
            blf.color(font, *color)
            blf.position(font, left + x * s, top - y * s, 0)
            blf.draw(font, t)

        def hit(action, x, y, width, height):
            a, b = left + x * s, top - y * s
            self.actions.append((action, a, b - height * s, a + width * s, b))
            return self.focus == action

        def button(action, x, y, width, t, on=False):
            hover = hit(action, x, y, width, 37)
            fill(x, y, width, 37, gold if on else active if hover else (0.145, 0.201, 0.215, 1))
            if hover:
                fill(x, y + 35, width, 2, text)
            label(x + 15, y + 24, t, 14, bg if on else text, width - 24)

        gpu.state.blend_set("ALPHA")
        try:
            fill(-left / s, -(h - top) / s, w / s, h / s, bg)
            label(0, 29, "旧海之下", 25, gold)
            fill(133, 8, 1, 24, line)
            label(153, 27, "人物造型工作台", 19)
            label(744, 25, "BLENDER   /   本地工作区", 13, secondary)
            fill(0, 52, 932, 1, line)
            button("head_tab", 0, 65, 118, "头部造型", not self.figure)
            button("body_tab", 125, 65, 118, "全身造型", self.figure)
            button("tool", 349, 65, 110, "工具试件", self.scope == "tool")
            button("character", 466, 65, 113, "人物工程", self.scope == "character")
            if self.figure:
                button("female", 0, 106, 143, "5  Studio 女")
                button("male", 149, 106, 139, "6  Studio 男")
                button("hm08", 295, 106, 145, "7  hm08 分层")
                button("layered", 446, 106, 133, "8  接原工程")
                if self.scope == "tool":
                    button("dress", 598, 65, 153, "9  试穿曲边裁片")
                    button("animate", 759, 65, 173, "0  动作与支撑")
            else:
                label(
                    0,
                    124,
                    (
                        "本机试验  /  完整保留底网，另开可编辑副本"
                        if self.scope == "tool"
                        else "独立命名  /  存入人物目录，与工具试件分开"
                    ),
                    13,
                    secondary,
                )
            cards = FIGURE if self.figure else bases.NATIVE
            for i, (key, name) in enumerate(cards.items()):
                x = i * 296
                hover = hit(key, x, 147, 283, 339)
                fill(x, 147, 283, 339, active if hover else panel)
                if key in self.images:
                    tex = gpu.texture.from_image(self.images[key])
                    draw_texture_2d(tex, (left + (x + 19) * s, top - 397 * s), 245 * s, 245 * s)
                fill(x, 399, 283, 1, gold if hover else line)
                label(x + 15, 428, name, 18, gold if hover else text)
                label(x + 231, 428, "0" + str(i + (3 if self.figure else 1)), 14, gold)
                label(
                    x + 15,
                    455,
                    ("13,380 点  ·  比例与局部雕刻", "3 组裁片  ·  抬臂与跨步")[i]
                    if self.figure
                    else ("4,364 点  ·  MPFB 原生头部", "12,466 点  ·  独立眼球与口腔")[i],
                    13,
                    secondary,
                )
                label(
                    x + 15,
                    475,
                    ("局部点号回写  /  Blender Studio 参照", "MPFB 蒙皮  /  UAL1 动作库")[i]
                    if self.figure
                    else ("配对形变  /  CC0", "两条身份轴  /  Apache 2.0")[i],
                    12,
                    secondary,
                )
            label(617, 91, "继续上次工作", 20)
            fill(617, 116, 315, 370, panel)
            r = self.recent
            if r:
                label(637, 153, r["title"], 18, gold, 270)
                for j, (key, name) in enumerate(
                    [
                        ("project", "工程"),
                        ("source", "底网"),
                        ("version", "版本"),
                        ("parent", "父版"),
                        ("state", "状态"),
                    ]
                ):
                    label(637, 187 + 30 * j, name, 13, faint)
                    label(694, 187 + 30 * j, r[key], 14, text, 215)
                fill(637, 328, 273, 1, line)
                label(637, 354, "上次记录", 12, secondary)
                label(637, 381, r["note"], 13, text, 270)
                button("resume", 637, 427, 122, r["action"], True)
            else:
                label(637, 161, "没有可续作的工程", 17, secondary)
                label(637, 196, self.problem or "从左侧新建，或打开指定版本。", 13, secondary, 270)
                label(637, 221, "仅记录明确打开或保存的进度。", 13, secondary)
                label(637, 246, "批量出图不会改动这里。", 13, secondary)
            button("file", 770 if r else 637, 427, 140, "打开指定工程")
            fill(0, 509, 932, 1, line)
            if self.scope == "tool":
                for j, (title, links) in enumerate(
                    (
                        ("工具复查", FITTING if self.figure else REVIEWS),
                        ("历史样本 · 只读", BODY_REVIEWS if self.figure else ARCHIVES),
                    )
                ):
                    y = 524 + 48 * j
                    label(0, y + 24, title, 14, secondary)
                    for i, (caption, path) in enumerate(links):
                        x = 146 + 266 * i
                        if path.is_file():
                            button("archive" + str(3 * j + i), x, y, 254, caption)
                        else:
                            label(x + 12, y + 24, caption + "  ·  无本机记录", 12, faint)
            else:
                label(0, 550, "独立的工程与版本记录", 16, gold)
                label(
                    0,
                    584,
                    "新建时选择底网并输入工程名。上次记录、工作副本、版本与检视页都保存在人物目录。",
                    14,
                    secondary,
                )
                label(0, 609, ".local / old_sea_characters /", 13, faint)
            label(
                0,
                644,
                self.error
                or (
                    (
                        "5–7 分层编辑与制衣    8 另开副本    "
                        + ("9 独立试穿    " if self.scope == "tool" else "")
                        + "Enter 续作"
                    )
                    if self.figure
                    else "点击底网开始    /    1、2 头部    3、4 全身    O 打开工程    Enter 续作"
                ),
                13,
                gold if self.error else secondary,
                926,
            )
        finally:
            gpu.state.blend_set("NONE")

    def leave(self, context, args):
        context.window_manager.event_timer_remove(self._timer)
        bpy.types.SpaceView3D.draw_handler_remove(self._handler, "WINDOW")
        for image in self.images.values():
            bpy.data.images.remove(image)
        context.window.cursor_modal_restore()
        self.area.tag_redraw()
        if context.screen.show_fullscreen:
            bpy.ops.screen.screen_full_area(use_hide_panels=True)

        def load():
            try:
                _main(args)
            except Exception as exc:  # noqa: BLE001 - show launch failures in Blender after the menu closes
                import traceback

                traceback.print_exc()
                error = str(exc)

                def draw(panel, ctx):
                    panel.layout.label(text=error[:120])
                    panel.layout.label(text="原件保留，请重新启动工作台")

                bpy.context.window_manager.popup_menu(draw, title="打开失败", icon="ERROR")

        bpy.app.timers.register(load, first_interval=0.2)
        return {"FINISHED"}

    def modal(self, context, event):
        global _pending
        if _pending:
            request = _pending
            _pending = None
            return self.leave(context, request)
        if event.type == "TIMER":
            return {"PASS_THROUGH"}
        if event.type in {"MOUSEMOVE", "LEFTMOUSE"}:
            x, y = event.mouse_region_x, event.mouse_region_y
            action = next(
                (a for a, x0, y0, x1, y1 in self.actions if x0 <= x <= x1 and y0 <= y <= y1), ""
            )
            if self.focus != action:
                self.focus = action
                context.window.cursor_modal_set("HAND" if action else "DEFAULT")
                self.area.tag_redraw()
            if event.type != "LEFTMOUSE" or event.value != "PRESS":
                return {"RUNNING_MODAL"}
        elif event.value == "PRESS":
            action = {
                "ONE": "mpfb",
                "TWO": "gnm",
                "THREE": "body",
                "FOUR": "motion",
                "FIVE": "female",
                "SIX": "male",
                "SEVEN": "hm08",
                "EIGHT": "layered",
                "NINE": "dress",
                "ZERO": "animate",
                "O": "file",
                "RET": "resume",
                "NUMPAD_ENTER": "resume",
            }.get(event.type)
            if event.oskey or event.ctrl:
                return {"PASS_THROUGH"}
        else:
            return {"RUNNING_MODAL"}
        if action in ("head_tab", "body_tab"):
            self.figure = action == "body_tab"
            self.area.tag_redraw()
        elif action == "animate" and self.scope == "tool":
            current = WORK / "motion/sleeve/versions/planted"
            if (current / "revision.json").is_file():
                return self.leave(context, ["open", str(current)])
            docs = WORK.parents[1] / "docs/art_assets/evidence/old_sea/world/workbench/motion/inputs"
            args = ["open", "--base", "body", "--editable", "--pose", "probe", "--frame", "6",
                    "--show", "guide", "rod", "--name", "动作 · 无衣层试件"]
            for name in ("source", "pin", "sole"):
                args.extend(["--operations", str(docs / (name + ".json"))])
            return self.leave(context, args)
        elif action == "dress" and self.scope == "tool":
            if not (WORK / "paper/bin/python").is_file():
                self.error = "请先在工作台目录运行 ./studio.command paper-setup"
                return {"RUNNING_MODAL"}
            return self.leave(
                context,
                [
                    "open",
                    "--base",
                    "body",
                    "--editable",
                    "--pose",
                    "probe",
                    "--frame",
                    "6",
                    "--show",
                    "guide",
                    "rod",
                    "--name",
                    "试穿 · 三组独立试片",
                    "--operations",
                    str(bases.ROOT / "recipes/fixtures/dress.json"),
                ],
            )
        elif action in ("female", "male", "hm08"):
            base = "body" if action == "hm08" else "studio"
            if self.scope == "character":
                bpy.ops.old_sea.project("INVOKE_DEFAULT", base=base, variant=action)
            else:
                extra = (
                    ["--editable", "--levels", "2"] if action == "hm08" else ["--variant", action]
                )
                return self.leave(context, ["open", "--base", base, *extra])
        elif action in FIGURE:
            args = ["open", "--base", "body", "--name", FIGURE[action] + " · 工具试件"]
            if action == "motion":
                args.extend(MOTION_SAMPLE)
            if self.scope == "character":
                bpy.ops.old_sea.project("INVOKE_DEFAULT", base="body", motion=action == "motion")
            else:
                return self.leave(context, args)
        elif action in bases.NATIVE:
            if self.scope == "character":
                bpy.ops.old_sea.project("INVOKE_DEFAULT", base=action)
            else:
                return self.leave(
                    context,
                    ["open", "--base", action, "--name", bases.NATIVE[action] + " · 工具试件"],
                )
        elif action in ("tool", "character"):
            self.scope = action
            self.recent, self.problem = recent(action)
            self.area.tag_redraw()
        elif action == "resume" and self.recent:
            return self.leave(context, self.recent["argv"])
        elif action in ("file", "layered"):
            start = CHARACTERS if self.scope == "character" else WORK
            bpy.ops.old_sea.choose(
                "INVOKE_DEFAULT",
                layered=action == "layered",
                filepath=str(start if start.exists() else start.parent) + "/",
            )
        elif action and action.startswith("archive"):
            path = (FITTING + BODY_REVIEWS if self.figure else REVIEWS + ARCHIVES)[int(action[-1])][
                1
            ]
            if path.is_file():
                bpy.ops.wm.url_open(url=path.as_uri())
        return {"RUNNING_MODAL"}


def install(main):
    global _main
    _main = main
    ctx = bpy.context
    ctx.preferences.use_preferences_save = False
    ctx.preferences.view.show_splash = False
    if bpy.app.background:
        print("工作台", bases.NATIVE, FIGURE, recent())
        return
    for cls in (OS_OT_choose, OS_OT_project, OS_OT_home):
        bpy.utils.register_class(cls)

    def in_view(action):
        win = bpy.context.window_manager.windows[0]
        area = max((a for a in win.screen.areas if a.type == "VIEW_3D"), key=lambda a: a.width)
        region = next(r for r in area.regions if r.type == "WINDOW")
        with bpy.context.temp_override(window=win, screen=win.screen, area=area, region=region):
            action()

    def start():
        def focus():
            space = bpy.context.space_data
            space.show_gizmo = False
            space.overlay.show_overlays = False
            if not bpy.context.screen.show_fullscreen:
                bpy.ops.screen.screen_full_area(use_hide_panels=True)

        in_view(focus)
        bpy.app.timers.register(
            lambda: in_view(lambda: bpy.ops.old_sea.home("INVOKE_DEFAULT")), first_interval=0.2
        )

    bpy.app.timers.register(start, first_interval=0.3)
