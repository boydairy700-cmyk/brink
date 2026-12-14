extends RefCounted

enum Kind { SAW, BEAM, PISTON, SPINNER }

var kind: int = Kind.SAW
var pos := Vector2.ZERO
var armed := false
var t := 0.0
var graze_cd := 0.0
var hot := 0.0
var dead := false

# saw
var radius := 46.0
var base_x := 360.0
var amp := 120.0
var freq := 1.0
var phase := 0.0
var spin := 0.0
var spin_speed := 6.0

# beam
var thick := 24.0
var gap_x := 360.0
var gap_w := 220.0
var fire_y := 240.0

# piston
var side := -1
var max_len := 280.0
var cur_len := 0.0
var piston_h := 92.0
var fire_t := -1.0

# spinner
var pivot := Vector2.ZERO
var seg_len := 300.0
var seg_ang := 0.0
var seg_speed := 1.8
var seg_rad := 17.0

const LANE_L := 74.0
const LANE_R := 646.0


func update(dt: float, scroll: float) -> void:
	t += dt
	pos.y += scroll * dt
	graze_cd = maxf(0.0, graze_cd - dt)
	hot = maxf(0.0, hot - dt * 3.2)
	match kind:
		Kind.SAW:
			pos.x = base_x + sin(t * freq + phase) * amp
			spin += spin_speed * dt
			armed = true
		Kind.BEAM:
			armed = pos.y >= fire_y
		Kind.PISTON:
			if fire_t < 0.0 and pos.y >= 160.0:
				fire_t = 0.0
			if fire_t >= 0.0:
				fire_t += dt
			if fire_t < 0.0:
				armed = false
				cur_len = 0.0
			elif fire_t < 0.46:
				armed = false
				cur_len = 0.0
			elif fire_t < 0.62:
				armed = true
				cur_len = max_len * (fire_t - 0.46) / 0.16
			elif fire_t < 1.30:
				armed = true
				cur_len = max_len
			elif fire_t < 1.56:
				armed = false
				cur_len = max_len * (1.0 - (fire_t - 1.30) / 0.26)
			else:
				armed = false
				cur_len = 0.0
		Kind.SPINNER:
			pivot.y = pos.y
			armed = pos.y >= 120.0
			seg_ang += seg_speed * dt


func charge() -> float:
	# 0..1 for beam telegraph, based on how far it has come down
	if kind != Kind.BEAM:
		return 0.0
	return clampf((pos.y + 180.0) / (fire_y + 180.0), 0.0, 1.0)


func rect_() -> Rect2:
	if side < 0:
		return Rect2(-120.0, pos.y - piston_h * 0.5, 120.0 + cur_len, piston_h)
	return Rect2(720.0 - cur_len, pos.y - piston_h * 0.5, cur_len + 120.0, piston_h)


func sdf(p: Vector2) -> float:
	match kind:
		Kind.SAW:
			return p.distance_to(pos) - radius
		Kind.BEAM:
			var g0 := gap_x - gap_w * 0.5
			var g1 := gap_x + gap_w * 0.5
			var dl := _rect_dist(p, Rect2(-140.0, pos.y - thick * 0.5, g0 + 140.0, thick))
			var dr := _rect_dist(p, Rect2(g1, pos.y - thick * 0.5, 720.0 + 140.0 - g1, thick))
			return minf(dl, dr)
		Kind.PISTON:
			return _rect_dist(p, rect_())
		Kind.SPINNER:
			var a := pivot + Vector2(cos(seg_ang), sin(seg_ang)) * seg_len
			return _seg_dist(p, pivot, a) - seg_rad
	return 999.0


func _rect_dist(p: Vector2, r: Rect2) -> float:
	var c := r.get_center()
	var h := r.size * 0.5
	var d := (p - c).abs() - h
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var dd := ba.dot(ba)
	var h := 0.0
	if dd > 0.0001:
		h = clampf(pa.dot(ba) / dd, 0.0, 1.0)
	return (pa - ba * h).length()
