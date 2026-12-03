extends Node2D

@onready var body: Line2D = $body
@export var radius: int = 20

# Lizard leg proportions
@export var upper_len: float = 24.0
@export var lower_len: float = 26.0
@export var lateral_spread: float = 28.0
@export var forward_offset: float = 12.0
@export var step_distance: float = 32.0
@export var step_speed: float = 12.0

# Spine indices for [front_left, front_right, back_left, back_right]
@export var leg_indices: PackedInt32Array = [3, 3, 7, 7]
# Lateral side (-1 = left, +1 = right)
const LEG_SIDES: PackedFloat32Array = [-1.0, 1.0, -1.0, 1.0]
# Fixed joint bend sign per leg (-1.0 or +1.0) so joints never flip orientation
const BEND_SIGNS: PackedFloat32Array = [-1.0, 1.0, -1.0, 1.0]
# Diagonal gait partner index (0<->3, 1<->2)
const DIAGONAL_PARTNER: PackedInt32Array = [3, 2, 1, 0]

var leg_lines: Array[Line2D] = []
var foot_positions: PackedVector2Array = []
var step_from: PackedVector2Array = []
var step_to: PackedVector2Array = []
var step_progress: PackedFloat32Array = []
var sway_time: float = 0.0

func _ready() -> void:
	for i in range(0, body.points.size()):
		body.points[i] = Vector2(i * -radius, 200.0)

	var max_idx := maxi(body.points.size() - 1, 0)
	for idx in range(4):
		var line := Line2D.new()
		line.width = 4.5
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.default_color = body.default_color
		add_child(line)
		leg_lines.append(line)

		var spine_i := clampi(leg_indices[idx], 0, max_idx)
		var start_foot := body.points[spine_i] + Vector2(forward_offset, LEG_SIDES[idx] * lateral_spread)
		foot_positions.append(start_foot)
		step_from.append(start_foot)
		step_to.append(start_foot)
		step_progress.append(1.0)

func _process(delta: float) -> void:
	var body_pts := body.points
	if body_pts.is_empty():
		return

	var move := Vector2(
		Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
		Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
	)

	if move != Vector2.ZERO:
		var dir := move.normalized()
		sway_time += delta * 9.0
		var perp := Vector2(-dir.y, dir.x)
		# Subtle lateral head sway that ripples down the spine and tail
		var sway := perp * sin(sway_time) * 35.0
		body_pts[0] += (dir * 200.0 + sway) * delta

	for i in range(1, body_pts.size()):
		body_pts[i] = body_pts[i - 1] + (body_pts[i] - body_pts[i - 1]).limit_length(radius)

	body.points = body_pts
	_update_lizard_legs(body_pts, delta)

func _update_lizard_legs(body_pts: PackedVector2Array, delta: float) -> void:
	var max_idx := body_pts.size() - 1

	for idx in range(4):
		var spine_i := clampi(leg_indices[idx], 0, max_idx)
		var hip := body_pts[spine_i]
		var forward := _get_spine_forward(body_pts, spine_i)
		var side := LEG_SIDES[idx]
		var lateral := Vector2(-forward.y, forward.x) * side

		# Front legs reach forward; hind legs sit slightly further back
		var stride_bias := forward_offset if idx < 2 else forward_offset * 0.4
		var ideal_foot := hip + lateral * lateral_spread + forward * stride_bias

		# Only step if this leg is planted AND the opposite diagonal pair is planted
		var opposite_idx := (idx + 1) % 2 if idx < 2 else 2 + ((idx + 1) % 2)
		var can_step := step_progress[idx] >= 1.0 and step_progress[opposite_idx] >= 1.0

		if can_step and foot_positions[idx].distance_to(ideal_foot) > step_distance:
			# Overshoot slightly forward in the travel direction for a natural push-off
			var target := ideal_foot + forward * (step_distance * 0.45)
			step_from[idx] = foot_positions[idx]
			step_to[idx] = target
			step_progress[idx] = 0.0

			# Trigger diagonal partner if it is also close to needing a step
			var partner := DIAGONAL_PARTNER[idx]
			if step_progress[partner] >= 1.0:
				var p_spine := clampi(leg_indices[partner], 0, max_idx)
				var p_hip := body_pts[p_spine]
				var p_fwd := _get_spine_forward(body_pts, p_spine)
				var p_lat := Vector2(-p_fwd.y, p_fwd.x) * LEG_SIDES[partner]
				var p_bias := forward_offset if partner < 2 else forward_offset * 0.4
				var p_ideal := p_hip + p_lat * lateral_spread + p_fwd * p_bias
				if foot_positions[partner].distance_to(p_ideal) > step_distance * 0.65:
					step_from[partner] = foot_positions[partner]
					step_to[partner] = p_ideal + p_fwd * (step_distance * 0.45)
					step_progress[partner] = 0.0

		if step_progress[idx] < 1.0:
			step_progress[idx] = minf(step_progress[idx] + step_speed * delta, 1.0)
			var t := step_progress[idx]
			var smooth_t := t * t * (3.0 - 2.0 * t)
			foot_positions[idx] = step_from[idx].lerp(step_to[idx], smooth_t)

		var joint := _solve_two_bone_ik(hip, foot_positions[idx], upper_len, lower_len, BEND_SIGNS[idx])
		leg_lines[idx].points = PackedVector2Array([hip, joint, foot_positions[idx]])

func _get_spine_forward(body_pts: PackedVector2Array, idx: int) -> Vector2:
	if body_pts.size() < 2:
		return Vector2.RIGHT
	if idx > 0:
		var dir := body_pts[idx - 1] - body_pts[idx]
		if dir.length_squared() > 0.0001:
			return dir.normalized()
	var fallback := body_pts[0] - body_pts[min(1, body_pts.size() - 1)]
	return fallback.normalized() if fallback.length_squared() > 0.0001 else Vector2.RIGHT

func _solve_two_bone_ik(hip: Vector2, target: Vector2, l1: float, l2: float, bend_sign: float) -> Vector2:
	var to_target := target - hip
	var max_reach := maxf(l1 + l2 - 0.01, 0.01)
	var min_reach := absf(l1 - l2) + 0.01
	var dist := clampf(to_target.length(), min_reach, max_reach)
	var base_dir := to_target.normalized() if to_target.length_squared() > 0.0001 else Vector2.RIGHT

	var cos_angle := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var angle := acos(cos_angle) * bend_sign
	return hip + base_dir.rotated(angle) * l1
