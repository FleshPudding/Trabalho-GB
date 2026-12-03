extends Node2D

@onready var body: Line2D = $body
@export var radius: int = 20
@export var limb_angle: float = 0.8
@onready var limb_left: Line2D = $limb_left
@onready var limb_right: Line2D = $limb_right

@export var acceleration: float = 900.0
@export var max_speed: float = 260.0
@export var water_drag: float = 0.5

var velocity: Vector2 = Vector2.ZERO

func _ready() -> void:
	# Corpo
	for i in range(0, body.points.size()):
		body.points[i] = Vector2(i * 2, 200.0)

	# Nadadeiras
	for i in range(1, limb_left.points.size()):
		limb_left.points[i] = Vector2(i * 2, -200.0)

	for i in range(1, limb_right.points.size()):
		limb_right.points[i] = Vector2(i * 2, 400.0)

	var body_pts := body.points
	if body_pts.size() > 1:
		if limb_left.points.size() > 0:
			limb_left.points[0] = body_pts[1]
		if limb_right.points.size() > 0:
			limb_right.points[0] = body_pts[1]

func _process(delta: float) -> void:
	var body_pts := body.points
	var lb_lf_pts := limb_left.points
	var lb_rf_pts := limb_right.points

	var move := Vector2(
		Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
		Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
	)
	if move.length() > 1.0:
		move = move.normalized()

	if move != Vector2.ZERO:
		velocity = velocity.move_toward(move * max_speed, acceleration * delta)
	else:
		velocity *= exp(-water_drag * delta)
		if velocity.length() < 1.0:
			velocity = Vector2.ZERO

	if body_pts.size() > 0:
		body_pts[0] += velocity * delta

	for i in range(1, body_pts.size()):
		body_pts[i] = body_pts[i - 1] + (body_pts[i] - body_pts[i - 1]).limit_length(radius)
	body.points = body_pts

	var base_dir := Vector2.RIGHT
	if body_pts.size() > 1:
		var candidate := (body_pts[1] - body_pts[0]).normalized()
		if candidate != Vector2.ZERO:
			base_dir = candidate

	if body_pts.size() > 1 and lb_lf_pts.size() > 0:
		lb_lf_pts[0] = body_pts[1]
		for i in range(1, lb_lf_pts.size()):
			lb_lf_pts[i] = lb_lf_pts[i - 1] + base_dir.rotated(-limb_angle) * radius
		limb_left.points = lb_lf_pts

	if body_pts.size() > 1 and lb_rf_pts.size() > 0:
		lb_rf_pts[0] = body_pts[1]
		for i in range(1, lb_rf_pts.size()):
			lb_rf_pts[i] = lb_rf_pts[i - 1] + base_dir.rotated(limb_angle) * radius
		limb_right.points = lb_rf_pts
