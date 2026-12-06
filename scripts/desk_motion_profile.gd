class_name DeskMotionProfile
extends Resource

@export var follow_speed := 20.0
@export var lift := 0.045
@export_range(0.0, 1.0) var aim_lift_fraction := 0.0
@export var camera_pull := 0.0
@export var max_tilt_degrees := 9.0
@export var speed_tilt := 0.08
@export var acceleration_tilt := 0.004
@export var spring := 220.0
@export var damping := 18.0
@export var settle_speed := 14.0
@export var max_angular_speed := 5.0
@export var speed_limit := 2.8
@export var acceleration_limit := 24.0
@export var edge_soft_range := 0.09
@export_group("Paper")
@export var max_bend := 0.014
@export var flutter_strength := 0.004
@export var bend_recovery := 17.0
