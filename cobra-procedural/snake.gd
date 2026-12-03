extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready():
	var m = 0 
	
	for i in $Path2D.get_children():
		i.progress += 50 + m
		m += 50


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	
	var curve: Curve2D = $Path2D.curve
	var last_point = curve.get_point_position(curve.point_count - 1)
	
	var parts = $Path2D.get_children()
	
	if get_global_mouse_position().distance_to(last_point) > 10:
		curve.add_point(get_global_mouse_position())
	
	var one = curve.get_point_position(0)
	var two = curve.get_point_position(1)
	var offset = one.distance_to(two)
	
	if offset < parts[0].progress:
		for i in parts.size():
			parts[i].progress -= offset
		curve.remove_point(0)
	
	
	var old = parts[parts.size()-1].progress
	parts[parts.size()-1].progress += 3
	
	if parts[parts.size()-1].progress_ratio >= 1:
		parts[parts.size()-1].progress = old
		return
	parts[parts.size()-1].progress = old
	
	for i in parts.size():
		parts[i].progress += 3
