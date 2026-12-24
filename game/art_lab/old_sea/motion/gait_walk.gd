extends "res://art_lab/old_sea/motion/whitebody_walk.gd"
## Running uses the original support clock, root placement, withdraw and pose joins.
## Every gait has a right and left strike. Change gait by actually taking the
## intervening step. A bend starts and finishes with the same support foot.
enum { JOG = 13, FAST, LAUNCH_R, LAUNCH_L, JOG_STOP_R, JOG_STOP_L, BRAKE_R, BRAKE_L,
	TO_JOG_R, TO_JOG_L, TO_WALK_R, TO_WALK_L, TO_FAST_R, TO_FAST_L, SLOW_R, SLOW_L,
	WALK_BEND = 29, JOG_BEND = 37, LAST = 44 }

var pace: int = WALK


func _init(stage) -> void:
	super(stage)
	is_ready = names.size() == LAST and marks.has(JOG) and marks[JOG].has("左落地")


func start() -> void:
	if room.posture: room.posture.reset()
	pace = WALK
	super()


func advance(delta:float) -> void:
	if room.posture: room.posture.before(room)
	super(delta)
	if room.posture: room.posture.adjust(room,delta)


func status() -> String:
	if returning or hold or pending_review:
		return super()
	var mode := "连看" if review != Review.OFF else "手动"
	if queued_turn:
		return mode + ("    收步进弯" if walk_held else "    站稳转向")
	if not walk_held or clip == REST:
		return mode
	return "%s    %d 步    %s" % [mode, steps, {WALK:"走", JOG:"慢跑", FAST:"快跑"}[pace]]


func set_speed(jog: bool, sprint: bool) -> void:
	pace = FAST if sprint else (JOG if jog else WALK)


func _begin(fade: float, stand := "") -> void:
	if queued_turn or pace == WALK:
		super(fade, stand)
		return
	steps = 0
	last_side = ""
	_play(LAUNCH_L if left_first else LAUNCH_R, 0.0, fade, stand)


func _count(side: String) -> void:
	steps += 1
	last_side = side
	heel.emit(side, steps)
	# Review issues the same speed / turn / key-up requests as the keyboard.
	if review == Review.FIRST:
		match steps:
			4: pace = JOG
			10: pace = FAST
			17:
				queued_turn = TURN_L
				pace = JOG
			24: pace = WALK
			28: walk_held = false


func _strike(gait: int, side: String, fade := 0.0) -> void:
	_count(side)
	var left := int(side == LEFT)
	var entry := gait
	var at: float = ends[gait] * 0.5 * left
	if not walk_held:
		entry = {WALK:END_R - left, JOG:JOG_STOP_R + left, FAST:BRAKE_R + left}[gait]
	elif queued_turn:
		if gait == FAST:
			# Shorten one stride before asking for inward lean.
			entry = SLOW_R + left
		else:
			var first := WALK_BEND if gait == WALK else JOG_BEND
			entry = first + (queued_turn - TURN_L) * 2 + left
			queued_turn = NONE
	elif pace != gait:
		match gait:
			WALK: entry = TO_JOG_R + left
			JOG: entry = (TO_WALK_R if pace == WALK else TO_FAST_R) + left
			FAST: entry = SLOW_R + left
	if entry == gait and clip == gait and at > EPS:
		return
	_play(entry, at if entry == gait else 0.0, fade, side if fade else "")


func _inside_bend() -> bool:
	return clip >= WALK_BEND and tick < ends[clip] - EPS


func _interrupt() -> void:
	if hold or clip in [REST, LOWER, RAISE]:
		super()
		return
	if clip in [START_R, START_L, LAUNCH_R, LAUNCH_L]:
		if returning and walk_held:
			_resume_step()
		if not returning and not rejoining and not walk_held:
			if tick < marks[clip]["摆腿经过"] - 2.0:
				_withdraw()
			elif clip in [START_R, START_L]:
				var hit: float = marks[clip]["右跟着地" if clip == START_R else "左跟着地"]
				if tick >= hit - EPS and tick <= hit + 3.0:
					_stop_on(last_side, tick - hit, true)
		return
	if clip in [WALK, JOG, FAST] and not walk_held:
		# A release just after contact can still use this foot.
		var half: float = ends[clip] * 0.5
		var left := tick >= half
		var phase := tick - half if left else tick
		if phase <= (3.0 if clip == WALK else 1.5):
			var entry: int = {WALK:END_R, JOG:JOG_STOP_R, FAST:BRAKE_R}[clip]
			entry += (-1 if clip == WALK else 1) * int(left)
			_play(entry, phase, 5.0, LEFT if left else RIGHT)
		return
	if (walk_held or queued_turn) and marks[clip].has("双脚站定"):
		var side := LEFT if clip in [END_L, JOG_STOP_L, BRAKE_R] else RIGHT
		if tick >= marks[clip]["双脚站定"]:
			if not queued_turn:
				left_first = side == RIGHT
			_begin(8.0, side)
		elif clip in [END_L, END_R, JOG_STOP_R, JOG_STOP_L] and walk_held and tick <= 2.5:
			var gait: int = WALK if clip in [END_L, END_R] else JOG
			var phase: float = ends[gait] * 0.5 if side == LEFT else 0.0
			_play(gait, tick + phase, 5.0, side)


func _boundary() -> float:
	if clip in [JOG, FAST]:
		var half: float = ends[clip] * 0.5
		return half if tick < half - EPS else ends[clip]
	if _inside_bend():
		var step: float = ends[JOG if clip >= JOG_BEND else WALK] * 0.5
		return step * (floorf((tick + EPS) / step) + 1.0)
	if clip in [BRAKE_R, BRAKE_L]:
		var hit: float = marks[clip]["左脚着地" if clip == BRAKE_R else "右脚着地"]
		if tick < hit - EPS:
			return hit
	if (walk_held or queued_turn) and marks[clip].has("双脚站定"):
		var planted: float = marks[clip]["双脚站定"]
		if tick < planted - EPS:
			return planted
	return super()


func _next() -> void:
	match clip:
		REST:
			if review == Review.BEFORE:
				review = Review.FIRST
				_play(RAISE, 0.0, 8.0)
			else:
				super()
		RAISE:
			if review == Review.FIRST:
				pace = WALK
				left_first = false
				walk_held = true
			_arrived()
		START_R, START_L:
			if tick < ends[clip] - EPS:
				_count(RIGHT if clip == START_R else LEFT)
				if not walk_held:
					_stop_on(last_side, 0.0, true)
			else:
				var passing: float = marks[WALK]["左腿经过" if clip == START_R else "右腿经过"]
				_play(WALK, passing)
		WALK, JOG, FAST:
			_strike(clip, LEFT if tick < ends[clip] - EPS else RIGHT)
		LAUNCH_R, LAUNCH_L:
			_strike(JOG, RIGHT if clip == LAUNCH_R else LEFT)
		TO_JOG_R, TO_JOG_L, SLOW_R, SLOW_L:
			_strike(JOG, LEFT if clip % 2 else RIGHT)
		TO_FAST_R, TO_FAST_L:
			_strike(FAST, LEFT if clip == TO_FAST_R else RIGHT)
		TO_WALK_R, TO_WALK_L:
			_strike(WALK, LEFT if clip == TO_WALK_R else RIGHT)
		END_L, END_R, JOG_STOP_R, JOG_STOP_L, BRAKE_R, BRAKE_L:
			if tick >= ends[clip] - EPS:
				_arrived()
			elif clip in [BRAKE_R, BRAKE_L] and tick < marks[clip]["双脚站定"]:
				var side := LEFT if clip == BRAKE_R else RIGHT
				if walk_held:
					_strike(JOG, side)
				else:
					_count(side)
			else:
				_interrupt()
		LOWER:
			if review == Review.FIRST:
				review = Review.AFTER
			_play(REST)
		_:
			if clip < WALK_BEND:
				_arrived()
				return
			var gait: int = JOG if clip >= JOG_BEND else WALK
			var step := roundi(tick * 2.0 / ends[gait])
			var side := RIGHT if (clip + step) % 2 else LEFT
			if _inside_bend() and walk_held:
				_count(side)
			else:
				_strike(gait, side, 7.0 if _inside_bend() else 0.0)
