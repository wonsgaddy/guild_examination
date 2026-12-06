class_name DeskMotion
extends RefCounted

var velocity := Vector2.ZERO
var acceleration := Vector2.ZERO
var tilt := Vector2.ZERO
var angular_velocity := Vector2.ZERO
var _last_point := Vector2.ZERO


func reset(point: Vector2) -> void:
	_last_point = point
	velocity = Vector2.ZERO
	acceleration = Vector2.ZERO
	tilt = Vector2.ZERO
	angular_velocity = Vector2.ZERO


func update(point: Vector2, delta: float, settings: DeskMotionProfile, alignment: float) -> void:
	if delta <= 0.0 or delta > 0.5:
		reset(point)
		return
	var tick := minf(delta, 0.20)
	var speed := ((point - _last_point) / delta).limit_length(settings.speed_limit)
	_last_point = point
	var previous := velocity
	var rate := settings.settle_speed if speed.is_zero_approx() else 26.0
	velocity = velocity.lerp(speed, 1.0 - exp(-rate * tick))
	acceleration = acceleration.lerp(
		((velocity - previous) / delta).limit_length(settings.acceleration_limit),
		1.0 - exp(-22.0 * tick))
	var max_tilt := deg_to_rad(settings.max_tilt_degrees)
	var lag := velocity * settings.speed_tilt + acceleration * settings.acceleration_tilt
	var angle := Vector2(-lag.y, lag.x).limit_length(max_tilt) * alignment
	var steps := ceili(tick * 120.0)
	var step := tick / steps
	for i in steps:
		angular_velocity += ((angle - tilt) * settings.spring - angular_velocity * settings.damping) * step
		angular_velocity = angular_velocity.limit_length(settings.max_angular_speed)
		tilt = (tilt + angular_velocity * step).limit_length(max_tilt)
	if is_idle():
		velocity = Vector2.ZERO
		acceleration = Vector2.ZERO
		tilt = Vector2.ZERO
		angular_velocity = Vector2.ZERO


func is_idle() -> bool:
	return velocity.length_squared() < 0.000025 and acceleration.length_squared() < 0.0025 \
		and tilt.length_squared() < 0.00000025 and angular_velocity.length_squared() < 0.000025
