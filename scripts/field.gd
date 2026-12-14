extends Node2D

const Hazard = preload("res://scripts/hazard.gd")

signal graze_event(chain: int, x: float)
signal death_event(reason: String)

const W := 720.0
const H := 1280.0
const PY := 880.0
const LANE_L := 74.0
const LANE_R := 646.0
const P_RAD := 15.0
const GRAZE := 40.0
const HIT_R := 10.0

const C_TEAL := Color(0.24, 0.94, 0.89)
const C_WHITE := Color(0.96, 1.0, 1.0)
const C_HOT := Color(1.0, 0.42, 0.16)
const C_RED := Color(1.0, 0.15, 0.33)
const C_WALL := Color(0.075, 0.093, 0.155)
const C_WALL_LINE := Color(0.17, 0.22, 0.36)

enum St { IDLE, RUN, DEAD }

var state: int = St.IDLE
var t := 0.0
var depth := 0.0
var scroll := 430.0
var nerve := 100.0
var chain := 0
var chain_timer := 0.0
var best_chain := 0
var grazes := 0
var hazards: Array = []
var parts: Array = []
var px := 360.0
var ax := 360.0
var avx := 0.0
var tilt := 0.0
var trail: Array = []
var spawn_t := 0.9
var slow_t := 0.0
var hitstop := 0.0
var shake := 0.0
var dead_reason := ""
var flash := 0.0
var pop := 0.0
var wall_off := 0.0
var streaks: Array = []
var autopilot := false
var suicide := false
var bg_tex: GradientTexture2D
var vig_tex: GradientTexture2D
var danger := 0.0
var dust: Array = []
var glow_tex: GradientTexture2D


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.062, 0.078, 0.125))
	g.set_color(1, Color(0.010, 0.012, 0.020))
	bg_tex = GradientTexture2D.new()
	bg_tex.gradient = g
	bg_tex.width = 8
	bg_tex.height = 256
	bg_tex.fill_from = Vector2(0, 0)
	bg_tex.fill_to = Vector2(0, 1)

	var vg := Gradient.new()
	vg.set_color(0, Color(0, 0, 0, 0))
	vg.set_color(1, Color(0, 0, 0, 0.86))
	vg.add_point(0.55, Color(0, 0, 0, 0))
	vig_tex = GradientTexture2D.new()
	vig_tex.gradient = vg
	vig_tex.fill = GradientTexture2D.FILL_RADIAL
	vig_tex.fill_from = Vector2(0.5, 0.5)
	vig_tex.fill_to = Vector2(0.5, 0.02)
	vig_tex.width = 128
	vig_tex.height = 128

	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 1))
	gg.set_color(1, Color(1, 1, 1, 0))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = gg
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(0.5, 0.0)
	glow_tex.width = 128
	glow_tex.height = 128

	for i in 46:
		streaks.append({
			"x": randf_range(LANE_L + 6.0, LANE_R - 6.0),
			"y": randf_range(-60.0, H),
			"len": randf_range(30.0, 130.0),
			"a": randf_range(0.05, 0.16),
			"s": randf_range(1.4, 2.6),
		})
	for i in 30:
		dust.append({
			"x": randf_range(LANE_L + 12.0, LANE_R - 12.0),
			"y": randf_range(-60.0, H),
			"r": randf_range(0.9, 2.3),
			"a": randf_range(0.06, 0.20),
			"s": randf_range(0.15, 0.5),
		})
	randomize()


func start_run() -> void:
	state = St.RUN
	t = 0.0
	depth = 0.0
	scroll = 430.0
	nerve = 100.0
	chain = 0
	chain_timer = 0.0
	best_chain = 0
	grazes = 0
	hazards.clear()
	parts.clear()
	trail.clear()
	px = 360.0
	ax = 360.0
	avx = 0.0
	tilt = 0.0
	spawn_t = 0.55
	slow_t = 0.0
	hitstop = 0.0
	shake = 0.0
	flash = 0.0
	pop = 0.0
	dead_reason = ""
	suicide = false
	danger = 0.0


func stop() -> void:
	state = St.IDLE
	hazards.clear()
	parts.clear()


func _process(delta: float) -> void:
	var rdt := minf(delta, 0.05)
	if state == St.RUN:
		if autopilot:
			_autopilot()
		if hitstop > 0.0:
			hitstop -= rdt
			_update_visual(rdt * 0.15)
		else:
			var wdt := rdt
			if slow_t > 0.0:
				slow_t -= rdt
				wdt = rdt * 0.34
			_step(wdt, rdt)
	elif state == St.DEAD:
		for h in hazards:
			h.update(rdt * 0.10, scroll * 0.25)
		_update_particles(rdt * 0.30)
		_update_visual(rdt)
	else:
		_update_particles(rdt)
		_update_visual(rdt)
	queue_redraw()


func _step(dt: float, rdt: float) -> void:
	t += dt
	scroll = 430.0 + minf(t * 26.0, 640.0)
	var dy := scroll * dt
	depth += dy / 50.0
	wall_off -= dy

	px = clampf(px, LANE_L + P_RAD, LANE_R - P_RAD)
	var desired := (px - ax) * 16.0
	avx = lerpf(avx, desired, 1.0 - exp(-20.0 * dt))
	ax += avx * dt
	if ax < LANE_L + P_RAD:
		ax = LANE_L + P_RAD
		avx = maxf(avx, 0.0)
	elif ax > LANE_R - P_RAD:
		ax = LANE_R - P_RAD
		avx = minf(avx, 0.0)
	tilt = lerpf(tilt, clampf(avx / 1100.0, -1.0, 1.0), 1.0 - exp(-12.0 * dt))

	trail.push_front(Vector2(ax, PY))
	if trail.size() > 16:
		trail.pop_back()

	for h in hazards:
		h.update(dt, scroll)

	spawn_t -= dt
	if spawn_t <= 0.0 and (hazards.is_empty() or hazards[hazards.size() - 1].pos.y > 250.0):
		_spawn()
		spawn_t = maxf(0.62, 1.44 - t * 0.020)

	var p := Vector2(ax, PY)
	var min_d := 9999.0
	for h in hazards:
		var d: float = h.sdf(p)
		if h.armed and d < min_d:
			min_d = d
		if not h.armed:
			continue
		if d <= HIT_R:
			_die("touch")
			return
		if d <= GRAZE and h.graze_cd <= 0.0:
			h.graze_cd = 0.34
			h.hot = 1.0
			_graze(h, d)

	danger = clampf(1.0 - min_d / 90.0, 0.0, 1.0)

	nerve -= (5.4 + t * 0.08) * dt
	if nerve <= 0.0:
		nerve = 0.0
		_die("nerve")
		return
	if chain_timer > 0.0:
		chain_timer -= dt
		if chain_timer <= 0.0:
			chain = 0

	hazards = hazards.filter(func(h): return h.pos.y < H + 300.0 and not h.dead)
	_update_particles(dt)


func _spawn() -> void:
	var h = Hazard.new()
	var r := randf()
	var hard := clampf(t / 40.0, 0.0, 1.0)
	h.pos.y = -180.0
	if t < 6.0:
		h.kind = Hazard.Kind.SAW
	elif t < 13.0:
		h.kind = Hazard.Kind.SAW if r < 0.6 else Hazard.Kind.BEAM
	else:
		if r < 0.40:
			h.kind = Hazard.Kind.SAW
		elif r < 0.70:
			h.kind = Hazard.Kind.BEAM
		elif r < 0.87:
			h.kind = Hazard.Kind.PISTON
		else:
			h.kind = Hazard.Kind.SPINNER

	match h.kind:
		Hazard.Kind.SAW:
			h.radius = randf_range(40.0, 50.0)
			h.base_x = randf_range(LANE_L + 90.0, LANE_R - 90.0)
			h.amp = randf_range(60.0, 120.0 + hard * 110.0)
			h.freq = randf_range(0.7, 1.5)
			h.phase = randf_range(0.0, TAU)
			h.spin_speed = randf_range(5.0, 8.0) * (1.0 if randf() < 0.5 else -1.0)
		Hazard.Kind.BEAM:
			h.gap_w = randf_range(215.0, 265.0)
			var lo: float = LANE_L + h.gap_w * 0.5 + 6.0
			var hi: float = LANE_R - h.gap_w * 0.5 - 6.0
			h.gap_x = randf_range(lo, hi)
			h.fire_y = 260.0
		Hazard.Kind.PISTON:
			h.side = -1.0 if randf() < 0.5 else 1.0
			h.max_len = randf_range(210.0, 300.0 + hard * 80.0)
			h.piston_h = randf_range(84.0, 108.0)
		Hazard.Kind.SPINNER:
			h.side = -1.0 if randf() < 0.5 else 1.0
			h.pivot = Vector2(LANE_L if h.side < 0.0 else LANE_R, h.pos.y)
			h.seg_len = randf_range(250.0, 350.0)
			h.seg_ang = 0.0 if h.side < 0.0 else PI
			h.seg_speed = randf_range(1.3, 2.1) * (1.0 if randf() < 0.5 else -1.0)
	hazards.append(h)


func _graze(h, d: float) -> void:
	chain += 1
	chain_timer = 2.1
	best_chain = maxi(best_chain, chain)
	grazes += 1
	nerve = minf(100.0, nerve + 16.0 + minf(float(chain), 8.0) * 2.2)
	slow_t = 0.20
	hitstop = 0.030
	shake = maxf(shake, 4.5)
	flash = maxf(flash, 0.55)
	pop = 1.0
	var p := Vector2(ax, PY)
	var away: Vector2 = (p - h.pos).normalized()
	if away.length() < 0.1:
		away = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var n := 16 + mini(chain, 8)
	for i in n:
		var a: float = away.angle() + randf_range(-1.1, 1.1)
		var sp := randf_range(260.0, 980.0)
		parts.append({
			"p": p + away * 8.0,
			"v": Vector2(cos(a), sin(a)) * sp,
			"life": randf_range(0.22, 0.48),
			"max": 0.48,
			"c": Color(1.0, 0.75, 0.35) if i % 3 else C_WHITE,
			"s": randf_range(1.6, 3.4),
			"k": 1,
			"g": 220.0,
			"drag": 3.4,
		})
	for k in 2:
		parts.append({
			"p": p + away * 10.0,
			"v": Vector2.ZERO,
			"life": 0.26 - float(k) * 0.08,
			"max": 0.26,
			"c": C_WHITE,
			"s": 1.0,
			"k": 2,
			"g": 0.0,
			"drag": 0.0,
		})
	flash = maxf(flash, 0.85)
	shake = maxf(shake, 7.0)
	emit_signal("graze_event", chain, ax)


func _die(reason: String) -> void:
	if state == St.DEAD:
		return
	state = St.DEAD
	dead_reason = reason
	shake = 26.0
	flash = 1.0
	slow_t = 0.0
	var p := Vector2(ax, PY)
	if reason == "touch":
		for i in 30:
			var a := randf_range(0.0, TAU)
			var sp := randf_range(90.0, 720.0)
			parts.append({
				"p": p,
				"v": Vector2(cos(a), sin(a)) * sp,
				"life": randf_range(0.35, 1.0),
				"max": 1.0,
				"c": C_TEAL if i % 3 else C_WHITE,
				"s": randf_range(1.8, 4.2),
				"k": 1,
				"g": 320.0,
				"drag": 2.2,
			})
		parts.append({"p": p, "v": Vector2.ZERO, "life": 0.5, "max": 0.5, "c": C_WHITE, "s": 1.0, "k": 2, "g": 0.0, "drag": 0.0})
	else:
		for i in 18:
			var a := randf_range(0.0, TAU)
			var sp := randf_range(40.0, 260.0)
			parts.append({
				"p": p,
				"v": Vector2(cos(a), sin(a)) * sp,
				"life": randf_range(0.4, 1.1),
				"max": 1.1,
				"c": Color(0.6, 0.85, 0.95, 0.7),
				"s": randf_range(1.4, 3.0),
				"k": 1,
				"g": 60.0,
				"drag": 1.6,
			})
	emit_signal("death_event", reason)


func _update_particles(dt: float) -> void:
	var keep: Array = []
	for pt in parts:
		pt["life"] -= dt
		if pt["life"] <= 0.0:
			continue
		pt["p"] += pt["v"] * dt
		pt["v"] *= exp(-pt["drag"] * dt)
		pt["v"].y += pt["g"] * dt
		keep.append(pt)
	parts = keep


func _update_visual(rdt: float) -> void:
	shake = maxf(0.0, shake - rdt * 60.0)
	flash = maxf(0.0, flash - rdt * 3.6)
	pop = maxf(0.0, pop - rdt * 2.4)
	for s in streaks:
		s["y"] += scroll * rdt * s["s"]
		if s["y"] > H + 40.0:
			s["y"] = -60.0
			s["x"] = randf_range(LANE_L + 6.0, LANE_R - 6.0)
	for d in dust:
		d["y"] += scroll * rdt * d["s"]
		if d["y"] > H + 20.0:
			d["y"] = -20.0
			d["x"] = randf_range(LANE_L + 12.0, LANE_R - 12.0)


# ---------------------------------------------------------------- autopilot
func _threat(x: float) -> float:
	var q := Vector2(x, PY)
	var m := 400.0
	for h in hazards:
		var tta: float = (PY - h.pos.y) / maxf(scroll, 1.0)
		if tta < -0.45 or tta > 2.4:
			continue
		var d := 400.0
		if h.kind == Hazard.Kind.SAW:
			var xx: float = h.base_x + sin((h.t + tta) * h.freq + h.phase) * h.amp
			d = absf(x - xx) - h.radius
		elif h.kind == Hazard.Kind.BEAM:
			var g0: float = h.gap_x - h.gap_w * 0.5
			var g1: float = h.gap_x + h.gap_w * 0.5
			if x > g0 and x < g1:
				d = minf(x - g0, g1 - x)
			else:
				d = -10.0
		elif h.kind == Hazard.Kind.PISTON:
			var rr: Rect2
			if h.side < 0.0:
				rr = Rect2(-120.0, PY - h.piston_h * 0.5, 120.0 + h.max_len, h.piston_h)
			else:
				rr = Rect2(720.0 - h.max_len, PY - h.piston_h * 0.5, h.max_len + 120.0, h.piston_h)
			d = _rect_d(x, q.y, rr)
		elif h.kind == Hazard.Kind.SPINNER:
			var a: float = h.seg_ang + h.seg_speed * tta
			var tip: Vector2 = h.pivot + Vector2(cos(a), sin(a)) * h.seg_len
			d = _seg_d(q, h.pivot, tip) - h.seg_rad
		var w: float = clampf(1.0 - absf(tta) / 2.0, 0.0, 1.0)
		if w <= 0.02:
			continue
		d = d / maxf(w, 0.30)
		m = minf(m, d)
	return m


func _autopilot() -> void:
	var best_x := ax
	var best_score := -1e12
	for i in range(57):
		var x := lerpf(LANE_L + P_RAD, LANE_R - P_RAD, float(i) / 56.0)
		var m := _threat(x)
		var score := -absf(m - 17.0) - absf(x - ax) * 0.05
		if m < 16.0:
			score -= 600.0
		if score > best_score:
			best_score = score
			best_x = x
	if suicide:
		var near = null
		var nd := 1e9
		for h in hazards:
			if not h.armed:
				continue
			var dd: float = absf(h.pos.y - PY)
			if dd < nd:
				nd = dd
				near = h
		if near != null:
			best_x = near.pos.x
	px = best_x


func _rect_d(x: float, y: float, r: Rect2) -> float:
	var c := r.get_center()
	var hh := r.size * 0.5
	var d := Vector2(absf(x - c.x), absf(y - c.y)) - hh
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)


func _seg_d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var dd := ba.dot(ba)
	var hh := 0.0
	if dd > 0.0001:
		hh = clampf(pa.dot(ba) / dd, 0.0, 1.0)
	return (pa - ba * hh).length()


# ------------------------------------------------------------------- drawing
func _draw() -> void:
	draw_texture_rect(bg_tex, Rect2(-120, -120, W + 240, H + 240), false)
	_draw_walls()
	for h in hazards:
		_draw_hazard(h)
	_draw_particles()
	if state != St.DEAD:
		_draw_player()
	var va := 0.55 + danger * 0.25
	draw_texture_rect(vig_tex, Rect2(-120, -120, W + 240, H + 240), false, Color(1, 1, 1, va))
	if flash > 0.0:
		draw_rect(Rect2(-120, -120, W + 240, H + 240), Color(1.0, 0.55, 0.35, flash * 0.10))
	if nerve < 32.0 and state == St.RUN:
		var pulse := 0.5 + 0.5 * sin(t * 9.0)
		draw_rect(Rect2(-120, -120, W + 240, H + 240), Color(1.0, 0.12, 0.2, (1.0 - nerve / 32.0) * (0.06 + 0.06 * pulse)))


func _draw_walls() -> void:
	draw_rect(Rect2(-120, -120, LANE_L + 120, H + 240), Color(0.050, 0.062, 0.104))
	draw_rect(Rect2(LANE_R, -120, W - LANE_R + 120, H + 240), Color(0.050, 0.062, 0.104))
	for i in 3:
		var w := 16.0
		var a2 := 0.13 - float(i) * 0.038
		draw_rect(Rect2(LANE_L - float(i + 1) * w, -120, w, H + 240), Color(0.09, 0.15, 0.24, a2))
		draw_rect(Rect2(LANE_R + float(i) * w, -120, w, H + 240), Color(0.09, 0.15, 0.24, a2))
	var sp := 150.0
	var y := fmod(wall_off, sp) - sp
	while y < H + sp:
		draw_line(Vector2(-120, y), Vector2(LANE_L - 8.0, y - 30.0), C_WALL_LINE, 3.0)
		draw_line(Vector2(LANE_R + 8.0, y - 30.0), Vector2(W + 120, y), C_WALL_LINE, 3.0)
		y += sp
	draw_line(Vector2(LANE_L, -120), Vector2(LANE_L, H + 120), Color(0.20, 0.88, 0.84, 0.34), 2.0)
	draw_line(Vector2(LANE_R, -120), Vector2(LANE_R, H + 120), Color(0.20, 0.88, 0.84, 0.34), 2.0)
	for d in dust:
		draw_circle(Vector2(d["x"], d["y"]), d["r"], Color(0.62, 0.92, 1.0, d["a"]))
	for s in streaks:
		var a: float = s["a"] * (0.45 + 0.55 * clampf(scroll / 900.0, 0.0, 1.0))
		draw_line(Vector2(s["x"], s["y"]), Vector2(s["x"], s["y"] - s["len"]), Color(0.55, 0.95, 1.0, a), 1.6)


func _draw_player() -> void:
	var p := Vector2(ax, PY)
	draw_texture_rect(glow_tex, Rect2(p - Vector2(230, 230), Vector2(460, 460)), false, Color(0.20, 0.85, 0.85, 0.085))
	draw_texture_rect(glow_tex, Rect2(p - Vector2(95, 95), Vector2(190, 190)), false, Color(0.35, 1.0, 0.96, 0.20))
	for i in range(trail.size()):
		var f := 1.0 - float(i) / float(trail.size())
		draw_circle(trail[i], 11.0 * f, Color(0.22, 0.92, 0.88, 0.10 * f))
	for i in range(trail.size()):
		var f := 1.0 - float(i) / float(trail.size())
		draw_circle(trail[i], 4.2 * f, Color(0.78, 1.0, 0.98, 0.14 * f))
	draw_texture_rect(glow_tex, Rect2(p - Vector2(52, 52), Vector2(104, 104)), false, Color(0.5, 1.0, 0.97, 0.30))
	var ang := tilt * 0.8 + sin(t * 2.0) * 0.06
	var spike := PackedVector2Array([
		p + Vector2(cos(ang), sin(ang)) * 24.0,
		p + Vector2(cos(ang + PI * 0.5), sin(ang + PI * 0.5)) * 7.0,
		p + Vector2(cos(ang + PI), sin(ang + PI)) * 24.0,
		p + Vector2(cos(ang + PI * 1.5), sin(ang + PI * 1.5)) * 7.0,
	])
	draw_colored_polygon(spike, Color(0.80, 1.0, 0.98, 0.45))
	draw_circle(p, 15.0, Color(0.55, 1.0, 0.97, 0.85))
	draw_circle(p, 7.5, C_WHITE)
	var frac := clampf(nerve / 100.0, 0.0, 1.0)
	var rc := Color(0.24, 0.94, 0.89, 0.85) if frac > 0.34 else Color(1.0, 0.32, 0.28, 0.95)
	draw_arc(p, 33.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 44, rc, 3.0, true)


func _draw_hazard(h) -> void:
	var glow: float = 0.05 + h.hot * 0.14
	match h.kind:
		Hazard.Kind.SAW:
			var gr: float = h.radius * 2.6
			draw_texture_rect(glow_tex, Rect2(h.pos - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)), false, Color(1.0, 0.38, 0.14, 0.16 + h.hot * 0.35))
			var pts := PackedVector2Array()
			var n := 13
			for i in n * 2:
				var a: float = h.spin + TAU * float(i) / float(n * 2)
				var rr: float = h.radius if i % 2 == 0 else h.radius * 0.76
				pts.append(h.pos + Vector2(cos(a), sin(a)) * rr)
			draw_colored_polygon(pts, Color(0.13, 0.11, 0.14))
			pts.append(pts[0])
			draw_polyline(pts, C_HOT, 3.0, true)
			for i in 3:
				var a2: float = h.spin * 0.55 + TAU * float(i) / 3.0
				draw_line(h.pos, h.pos + Vector2(cos(a2), sin(a2)) * h.radius * 0.60, Color(0.95, 0.38, 0.16, 0.30), 4.0)
			draw_arc(h.pos, h.radius * 0.50, 0.0, TAU, 26, Color(1.0, 0.55, 0.25, 0.45), 2.0, true)
			draw_circle(h.pos, h.radius * 0.30, Color(0.95, 0.40, 0.18, 0.85))
			draw_circle(h.pos, h.radius * 0.12, Color(1.0, 0.9, 0.75, 0.9))
		Hazard.Kind.BEAM:
			var g0: float = h.gap_x - h.gap_w * 0.5
			var g1: float = h.gap_x + h.gap_w * 0.5
			if not h.armed:
				var charge: float = h.charge()
				var al := 0.20 + 0.60 * charge * (0.6 + 0.4 * sin(h.t * 26.0))
				draw_line(Vector2(-120, h.pos.y), Vector2(g0, h.pos.y), Color(1.0, 0.45, 0.25, al), 2.0)
				draw_line(Vector2(g1, h.pos.y), Vector2(W + 120, h.pos.y), Color(1.0, 0.45, 0.25, al), 2.0)
				draw_circle(Vector2(g0, h.pos.y), 4.0 + 5.0 * charge, Color(1.0, 0.6, 0.3, 0.9))
				draw_circle(Vector2(g1, h.pos.y), 4.0 + 5.0 * charge, Color(1.0, 0.6, 0.3, 0.9))
			else:
				for i in 2:
					var ex := 6.0 + float(i) * 9.0
					draw_rect(Rect2(-120, h.pos.y - h.thick * 0.5 - ex, g0 + 120, h.thick + ex * 2.0), Color(1.0, 0.35, 0.15, 0.10))
					draw_rect(Rect2(g1, h.pos.y - h.thick * 0.5 - ex, W + 120 - g1, h.thick + ex * 2.0), Color(1.0, 0.35, 0.15, 0.10))
				draw_rect(Rect2(-120, h.pos.y - h.thick * 0.5, g0 + 120, h.thick), Color(1.0, 0.42, 0.16))
				draw_rect(Rect2(g1, h.pos.y - h.thick * 0.5, W + 120 - g1, h.thick), Color(1.0, 0.42, 0.16))
				draw_line(Vector2(-120, h.pos.y), Vector2(g0, h.pos.y), Color(1.0, 0.95, 0.8, 0.9), 2.0)
				draw_line(Vector2(g1, h.pos.y), Vector2(W + 120, h.pos.y), Color(1.0, 0.95, 0.8, 0.9), 2.0)
		Hazard.Kind.PISTON:
			var r: Rect2 = h.rect_()
			if not h.armed and h.fire_t >= 0.0 and h.fire_t < 0.46:
				var c: float = clampf(h.fire_t / 0.46, 0.0, 1.0)
				var wy: float = h.pos.y
				var wx := LANE_L if h.side < 0.0 else LANE_R
				draw_line(Vector2(wx, wy - h.piston_h * 0.5), Vector2(wx, wy + h.piston_h * 0.5), Color(1.0, 0.5, 0.2, 0.3 + 0.6 * c), 3.0 + 3.0 * c)
			if h.cur_len > 1.0:
				for i in 2:
					var ex := 7.0 + float(i) * 8.0
					draw_rect(Rect2(r.position.x, r.position.y - ex, r.size.x, r.size.y + ex * 2.0), Color(1.0, 0.34, 0.14, 0.10))
				draw_rect(r, Color(0.14, 0.12, 0.15))
				var edge_x: float = r.position.x + r.size.x - 6.0 if h.side < 0.0 else r.position.x
				draw_rect(Rect2(edge_x - 3.0, r.position.y, 6.0, r.size.y), C_HOT)
				draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3.0), Color(0.9, 0.35, 0.15, 0.7))
				draw_rect(Rect2(r.position.x, r.position.y + r.size.y - 3.0, r.size.x, 3.0), Color(0.9, 0.35, 0.15, 0.7))
		Hazard.Kind.SPINNER:
			var a: Vector2 = h.pivot + Vector2(cos(h.seg_ang), sin(h.seg_ang)) * h.seg_len
			for i in 2:
				draw_line(h.pivot, a, Color(1.0, 0.35, 0.14, 0.10), h.seg_rad * 2.0 + 10.0 + float(i) * 10.0)
			draw_line(h.pivot, a, Color(0.14, 0.12, 0.15), h.seg_rad * 2.0)
			draw_line(h.pivot, a, C_HOT, 4.0)
			draw_circle(h.pivot, h.seg_rad * 0.9, Color(0.95, 0.4, 0.18, 0.9))
			draw_circle(a, h.seg_rad * 0.8, Color(1.0, 0.75, 0.4, 0.95))


func _draw_particles() -> void:
	for pt in parts:
		var f: float = clampf(pt["life"] / pt["max"], 0.0, 1.0)
		var c: Color = pt["c"]
		if pt["k"] == 2:
			var r: float = (1.0 - f) * 46.0 + 22.0
			draw_arc(pt["p"], r, 0.0, TAU, 32, Color(1.0, 0.72, 0.38, f * 0.75), 2.4 * f + 0.8, true)
		elif pt["k"] == 1:
			var tail: Vector2 = pt["v"] * -0.020
			draw_line(pt["p"], pt["p"] + tail, Color(c.r, c.g, c.b, f), pt["s"] * f + 0.6)
		else:
			draw_circle(pt["p"], pt["s"] * f, Color(c.r, c.g, c.b, f))
