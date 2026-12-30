class_name GrabRotation
extends RefCounted

const OneEuroFilter := preload("res://scripts/one_euro.gd")
const DEADZONE := 4.0

var prev_basis := Basis.IDENTITY
var raw_total := 0.0
var origin := 0.0
var active := false
var filter := OneEuroFilter.new(1.5, 0.04, 1.0)


func reset(basis: Basis) -> void:
	prev_basis = basis
	raw_total = 0.0
	origin = 0.0
	active = false
	filter.reset(0.0)


func step(current: Basis, delta: float) -> float:
	var aim := -current.z
	var prev_aim := -prev_basis.z
	if prev_aim.dot(aim) < -0.9999:
		prev_basis = current
		return filter.value if active else 0.0
	var prev_up := Quaternion(prev_aim, aim) * prev_basis.y
	var step_deg := -rad_to_deg(prev_up.signed_angle_to(current.y, aim))
	prev_basis = current
	raw_total += step_deg
	if not active:
		if absf(raw_total) <= DEADZONE:
			return 0.0
		active = true
		origin = raw_total
		filter.reset(0.0)
		return 0.0
	return filter.filter(raw_total - origin, delta)
