extends RefCounted
## A single clock for the flat-floor study. No gameplay body, scene displacement
## or camera input contributes a second source of travel.
const Join := preload("res://art_lab/old_sea/motion/pose_transition.gd")
enum { NONE, REST, START_R, START_L, WALK, END_L, END_R, TURN_L, TURN_R, ABOUT_L, ABOUT_R, RAISE, LOWER }
enum Review { OFF, BEFORE, FIRST, BREAK, SECOND, TURN, TOUCH, AGAIN, FINISH, AFTER }
const EPS := 0.00001
const LEFT := "Left"
const RIGHT := "Right"
signal take_changed(id: int)
signal heel(side: String, step: int)
signal review_finished

var room
var join := Join.new()
var names := {}
var marks := {}
var ends := {}
var offset := Transform3D.IDENTITY
var clip := REST
var tick := 0.0
var walk_held := false
var left_first := false
var raised := false
var queued_turn := NONE
var steps := 0
var last_side := ""
var review := Review.OFF
var goal := 0
var returning := false
var rejoining := false
var rejoin_speed := 0.0
var withdraw_from := 0.0
var withdraw_time := 0.0
var withdraw_end := 0.0
var hold := false
var pending_review := false
var is_ready := false


func _init(stage) -> void:
	room = stage
	for item: Dictionary in room.data.clips:
		var id := int(str(item.name).substr(1, 2))
		if str(item.name).begins_with("B"):
			id += LOWER
		names[id] = item.name
		marks[id] = {}
		ends[id] = float(item.frames - 1)
		for e: Dictionary in item.events:
			marks[id][e.name] = float(e.frame - 1)
	is_ready = names.size() == 12 and marks.has(WALK) and marks[WALK].has("左跟着地")


func start() -> void:
	offset = Transform3D.IDENTITY
	tick = 0.0
	steps = 0
	last_side = ""
	clip = REST
	room.show_take(names[REST])
	join.length = 0.0
	raised = false
	left_first = false
	hold = false
	returning = false
	rejoining = false
	stop()
	take_changed.emit(clip)


func stop() -> void:
	review = Review.OFF
	pending_review = false
	walk_held = false
	goal = 0
	queued_turn = NONE


func status() -> String:
	var text := "连看" if review != Review.OFF else "手动"
	if pending_review:
		return "站稳后连看"
	if returning:
		return text + "    半步撤回"
	if queued_turn:
		return text + "    接重后转身"
	if clip == WALK or clip == START_R or clip == START_L or clip == END_L or clip == END_R:
		var support := ("左" if last_side == LEFT else "右") + "脚接重" if steps else "换重"
		return text + "    %d 步    %s" % [steps, support]
	if hold:
		return text + "    提杖待行"
	if review == Review.TOUCH:
		return text + "    落杖中再出发"
	return text


func command(key: Key) -> bool:
	match key:
		KEY_W:
			walk(true, Input.is_key_pressed(KEY_SHIFT))
		KEY_S:
			stop()
			raised = false
		KEY_A: turn(TURN_L)
		KEY_D: turn(TURN_R)
		KEY_Q: turn(ABOUT_L)
		KEY_E: turn(ABOUT_R)
		KEY_F:
			stop()
			raised = not raised
		KEY_V:
			toggle_review()
		_: return false
	return true


func walk(enabled: bool, lead_left := false) -> void:
	if enabled:
		stop()
		left_first = lead_left
	walk_held = enabled


func turn(destination: int) -> void:
	var resume := walk_held and review == Review.OFF
	stop()
	walk_held = resume
	queued_turn = destination


func toggle_review() -> void:
	var cancel := review != Review.OFF or pending_review
	stop()
	raised = false
	pending_review = not cancel


func _play(id: int, at := 0.0, fade := 0.0, lock_side := "") -> void:
	var previous := join.snapshot(room) if fade else {}
	var root: Transform3D = room.pose("Root")
	var foot: Vector3 = room.landmark(lock_side + "Foot") if lock_side != "" else Vector3.ZERO
	clip = id
	tick = at
	hold = false
	returning = false
	rejoining = false
	room.show_take(names[id])
	room.observe(tick / room.fps)
	# Align the actual incoming root to the current location, even when the
	# incoming segment begins in the middle of a stride.
	offset = (root * room.pose("Root").affine_inverse()).orthonormalized()
	offset.origin.y = 0.0
	room.actor.transform = offset
	if lock_side != "":
		var shift: Vector3 = foot - room.landmark(lock_side + "Foot")
		shift.y = 0
		offset.origin += shift
		room.actor.transform = offset
	join.begin(room, previous, fade)
	join.apply(room, 0.0)
	room.pivot = room.landmark("Root")
	take_changed.emit(id)


func _seek(at: float, elapsed: float) -> void:
	tick = at
	room.observe(tick / room.fps)
	room.actor.transform = offset
	join.apply(room, elapsed)
	room.pivot = room.landmark("Root")


func _begin(fade: float, stand := "") -> void:
	if queued_turn:
		var id := queued_turn
		queued_turn = NONE
		_play(id, 0.0, fade, stand)
	else:
		steps = 0
		last_side = ""
		_play(START_L if left_first else START_R, 0.0, fade, stand)


func _arrived() -> void:
	if queued_turn or walk_held:
		_begin(0.0)
	elif raised:
		hold = true
	else:
		_play(LOWER)


func _stop_on(side: String, phase: float, first: bool) -> void:
	var fade := 10.0 if first else (6.0 if phase > EPS else 0.0)
	_play(END_L if side == LEFT else END_R, phase, fade, side if fade else "")


func _land(side: String, first: bool) -> void:
	last_side = side
	steps += 1
	heel.emit(side, steps)
	if goal and steps >= goal:
		goal = 0
		walk_held = false
	if not walk_held or queued_turn:
		_stop_on(side, 0.0, first)
	elif not first and side == RIGHT:
		_play(WALK)


func _withdraw() -> void:
	returning = true
	withdraw_from = tick
	withdraw_time = 0.0
	# Even a tap must finish lifting the pole before the lowering take starts.
	withdraw_end = maxf(join.length - join.elapsed, 6.0 + tick * 0.94)


func _resume_step() -> void:
	# Derivative of the unfinished Hermite retreat, in source frames per tick.
	# Ease back to the original speed without reversing the ankle in a single frame.
	var x := withdraw_time / withdraw_end
	rejoin_speed = (1.0 - x) * (1.0 - 3.0 * x - 6.0 * x * withdraw_from / withdraw_end)
	returning = false
	rejoining = rejoin_speed < 0.9999
	withdraw_from = tick
	withdraw_time = 0.0
	withdraw_end = 5.5
	if rejoin_speed < 0.0:
		withdraw_end = minf(withdraw_end, maxf(0.01, tick * 2.0 / -rejoin_speed))


func _interrupt() -> void:
	if pending_review and clip == REST:
		pending_review = false
		review = Review.BEFORE
		_play(REST, 0.0, 8.0)
	if hold:
		if queued_turn or walk_held:
			_begin(0.0)
		elif not raised:
			_play(LOWER)
		return
	if clip in [REST, LOWER, RAISE]:
		if queued_turn or walk_held:
			_begin(9.0)
		elif raised and clip != RAISE:
			_play(RAISE, 0.0, 7.0)
		return
	if clip in [START_R, START_L]:
		if returning and walk_held and not queued_turn:
			_resume_step()
		if not returning and not rejoining and (not walk_held or queued_turn):
			var hit: float = marks[clip]["右跟着地" if clip == START_R else "左跟着地"]
			if tick <= marks[clip]["摆腿经过"] - 2.0:
				_withdraw()
			elif tick >= hit - EPS and tick <= hit + 3.0:
				_stop_on(last_side, tick - hit, true)
		return
	if clip == WALK and (not walk_held or queued_turn):
		var left: float = marks[WALK]["左跟着地"]
		var phase := tick - left if tick >= left else tick
		if phase <= 3.0:
			_stop_on(LEFT if tick >= left else RIGHT, phase, false)
		return
	if clip in [END_L, END_R] and (queued_turn or walk_held):
		var side := LEFT if clip == END_L else RIGHT
		if tick <= 3.0 and walk_held and not queued_turn:
			_play(WALK, tick + (marks[WALK]["左跟着地"] if side == LEFT else 0.0), 6., side)
		elif tick >= marks[clip]["双脚站定"]:
			# The free leg has closed. Take the next input before the upper body settles.
			if not queued_turn:
				left_first = side == RIGHT
			_begin(9., side)

# Each advance ends at most at the next contact. The one-shot review sends
# the same requests as the keys and never plays a separate canned animation.
func _boundary() -> float:
	var end: float = ends[clip]
	match clip:
		REST:
			match review:
				Review.BEFORE: return 36.
				Review.BREAK: return 17.
				Review.AFTER: return 24.
		START_R, START_L:
			var contact: float = marks[clip]["右跟着地" if clip == START_R else "左跟着地"]
			if tick < contact - EPS:
				return contact
		WALK:
			var left: float = marks[WALK]["左跟着地"]
			if tick < left - EPS:
				return left
		END_L, END_R:
			var planted: float = marks[clip]["双脚站定"]
			if (walk_held or queued_turn) and tick < planted - EPS:
				return planted
		LOWER:
			if review == Review.TOUCH:
				return marks[LOWER]["将触地"]
	return end


func _next() -> void:
	match clip:
		REST:
			match review:
				Review.BEFORE:
					review = Review.FIRST
					_play(RAISE)
				Review.BREAK:
					review = Review.SECOND
					_review_walk(4, false)
				Review.AFTER:
					review = Review.OFF
					review_finished.emit()
				_:
					_play(REST)
		RAISE:
			if review == Review.FIRST:
				_review_walk(3, false)
			else:
				_arrived()
		START_R, START_L:
			if tick < ends[clip] - EPS:
				_land(RIGHT if clip == START_R else LEFT, true)
			else:
				var passing: float = marks[WALK]["左腿经过" if clip == START_R else "右腿经过"]
				_play(WALK, passing)
		WALK:
			_land(LEFT if tick < ends[WALK] - EPS else RIGHT, false)
		END_L, END_R:
			if tick < ends[clip] - EPS:
				_interrupt()
			elif review == Review.SECOND:
				review = Review.TURN
				_play(ABOUT_L)
			else:
				if review == Review.AGAIN:
					review = Review.FINISH
				_arrived()
		TURN_L, TURN_R, ABOUT_L, ABOUT_R:
			if review == Review.TURN:
				review = Review.TOUCH
			_arrived()
		LOWER:
			if review == Review.TOUCH:
				review = Review.AGAIN
				_review_walk(2, true)
			else:
				if review == Review.FIRST:
					review = Review.BREAK
				elif review == Review.FINISH:
					review = Review.AFTER
				_play(REST)


func _review_walk(count: int, with_left: bool) -> void:
	goal = count
	walk_held = true
	left_first = with_left
	_begin(0.0 if clip == RAISE else 9.0)


func advance(delta: float) -> void:
	var remaining: float = delta * room.fps
	_interrupt()
	while remaining > EPS and not hold:
		if rejoining:
			var used := minf(remaining, withdraw_end - withdraw_time)
			withdraw_time += used
			remaining -= used
			var x := withdraw_time / withdraw_end
			var mean := rejoin_speed + (1.0 - rejoin_speed) * x * x * (1.0 - 0.5 * x)
			_seek(maxf(0.0, withdraw_from + withdraw_time * mean), used)
			if withdraw_time >= withdraw_end - EPS:
				rejoining = false
				_interrupt()
			continue
		if returning:
			# Reverse only an uncommitted preparation. The support stays in place.
			var used := minf(remaining, withdraw_end - withdraw_time)
			withdraw_time += used
			remaining -= used
			var x := withdraw_time / withdraw_end
			_seek((1.0 - x) ** 2 * (withdraw_from * (1.0 + 2.0 * x) + x * withdraw_end), used)
			if withdraw_time >= withdraw_end - EPS:
				returning = false
				_arrived()
			continue
		var end := _boundary()
		var step := clampf(end - tick, 0.0, remaining)
		remaining -= step
		_seek(tick + step, step)
		if tick >= end - EPS:
			_next()
