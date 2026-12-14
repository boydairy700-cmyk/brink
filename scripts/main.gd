extends Node2D

const FieldScript = preload("res://scripts/field.gd")
const SfxScript = preload("res://scripts/sfx.gd")

const W := 720.0
const H := 1280.0
const C_TEAL := Color(0.24, 0.94, 0.89)
const C_WHITE := Color(0.96, 1.0, 1.0)
const C_DIM := Color(0.58, 0.68, 0.78)
const C_HOT := Color(1.0, 0.42, 0.16)

enum St { MENU, PLAY, OVER }

const T := {
	"ar": {
		"title": "على الحافة",
		"tag": "لا تنجو بالبعد.\nتنجو بالاقتراب.",
		"play": "العب",
		"best": "أفضل مسافة  %d م",
		"again": "مرة أخرى",
		"menu": "القائمة",
		"depth": "%d م",
		"touch": "لمستَها",
		"nerve": "نفدت جرأتك",
		"newbest": "أفضل مسافة جديدة",
		"bestline": "أفضل مسافة  %d م",
		"chainline": "أطول تسلسل  x%d",
		"hint": "اسحب بإصبعك، ولا تلمس شيئًا",
		"lang": "EN",
		"snd_on": "الصوت",
		"snd_off": "صامت",
	},
	"en": {
		"title": "BRINK",
		"tag": "You don't survive\nby keeping away.\nYou survive by almost touching.",
		"play": "PLAY",
		"best": "BEST  %d m",
		"again": "AGAIN",
		"menu": "MENU",
		"depth": "%d m",
		"touch": "YOU TOUCHED IT",
		"nerve": "YOUR NERVE GAVE OUT",
		"newbest": "NEW BEST",
		"bestline": "BEST  %d m",
		"chainline": "LONGEST CHAIN  x%d",
		"hint": "drag your thumb, don't touch anything",
		"lang": "ع",
		"snd_on": "SOUND",
		"snd_off": "MUTED",
	},
}

var lang := "ar"
var state: int = St.MENU
var field
var sfx
var FR: Font
var FB: Font
var FX: Font
var ui: CanvasLayer
var menu: Control
var hud: Control
var over: Control
var over_t := -1.0
var hint_t := 0.0
var best := 0
var muted := false
var autopilot := false
var selftest := false
var quit_after := false
var limit_s := 0.0
var suicide_at := 0.0
var st_t := 0.0
var st_graze := 0

var l_title: Label
var l_tag: Label
var l_best: Label
var l_depth: Label
var l_chain: Label
var l_hint: Label
var l_reason: Label
var l_score: Label
var l_bestline: Label
var l_chainline: Label
var b_play: Button
var b_again: Button
var b_menu: Button
var b_lang: Button
var b_snd: Button


func _ready() -> void:
	FR = load("res://fonts/Almarai-Regular.ttf")
	FB = load("res://fonts/Almarai-Bold.ttf")
	FX = load("res://fonts/Almarai-ExtraBold.ttf")

	field = FieldScript.new()
	add_child(field)
	field.graze_event.connect(_on_graze)
	field.death_event.connect(_on_death)

	sfx = SfxScript.new()
	add_child(sfx)

	var args := OS.get_cmdline_user_args()
	autopilot = "--autopilot" in args
	selftest = "--selftest" in args
	if autopilot or selftest:
		field.autopilot = true
		quit_after = true
	for a in args:
		if a.begins_with("--seconds="):
			limit_s = float(a.substr(10))
		if a.begins_with("--suicide="):
			suicide_at = float(a.substr(10))

	_load()
	_build_ui()
	_apply_lang()

	if selftest:
		_start()
	elif autopilot:
		await get_tree().create_timer(1.4).timeout
		_start()


# ------------------------------------------------------------------- UI build
func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)

	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(menu)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	ui.add_child(hud)

	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.visible = false
	ui.add_child(over)

	var dim := ColorRect.new()
	dim.color = Color(0.016, 0.020, 0.032, 0.985)
	dim.position = Vector2.ZERO
	dim.size = Vector2(W, H)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(dim)

	l_title = _mk_label(menu, "", 100, Vector2(0, 300), C_WHITE, FX)
	l_tag = _mk_label(menu, "", 34, Vector2(60, 452), C_DIM, FR)
	l_best = _mk_label(menu, "", 30, Vector2(0, 900), C_DIM, FR)
	b_play = _mk_btn(menu, "", Rect2(150, 690, 420, 126), 56, C_TEAL, _start)
	b_lang = _mk_btn(menu, "", Rect2(556, 54, 128, 66), 28, C_DIM, _toggle_lang)
	b_snd = _mk_btn(menu, "", Rect2(36, 54, 150, 66), 26, C_DIM, _toggle_snd)

	l_depth = _mk_label(hud, "", 50, Vector2(0, 24), Color(1, 1, 1, 0.92), FX)
	l_depth.text_direction = Control.TEXT_DIRECTION_LTR
	l_chain = _mk_label(hud, "", 40, Vector2(0, 92), C_TEAL, FX)
	l_chain.text_direction = Control.TEXT_DIRECTION_LTR
	l_chain.modulate.a = 0.0
	l_hint = _mk_label(hud, "", 30, Vector2(0, 980), C_DIM, FR)
	l_hint.size = Vector2(W, 110)
	l_hint.modulate.a = 0.0

	l_reason = _mk_label(over, "", 60, Vector2(0, 380), C_HOT, FX)
	l_score = _mk_label(over, "", 96, Vector2(0, 470), C_WHITE, FX)
	l_score.text_direction = Control.TEXT_DIRECTION_LTR
	l_bestline = _mk_label(over, "", 32, Vector2(0, 600), C_TEAL, FR)
	l_chainline = _mk_label(over, "", 32, Vector2(0, 660), C_DIM, FR)
	b_again = _mk_btn(over, "", Rect2(150, 760, 420, 120), 50, C_TEAL, _start)
	b_menu = _mk_btn(over, "", Rect2(240, 912, 240, 86), 32, C_DIM, _to_menu)


func _mk_label(parent: Control, txt: String, size: int, pos: Vector2, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.position = pos
	l.size = Vector2(W, size * 1.7)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _mk_btn(parent: Control, txt: String, rect: Rect2, size: int, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FB)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", C_WHITE)
	b.add_theme_color_override("font_pressed_color", C_WHITE)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		if st == "normal":
			sb.bg_color = Color(0.07, 0.11, 0.15, 0.55)
		elif st == "pressed":
			sb.bg_color = Color(0.14, 0.34, 0.34, 0.85)
		else:
			sb.bg_color = Color(0.11, 0.19, 0.24, 0.75)
		sb.border_color = Color(col.r, col.g, col.b, 0.75)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(rect.size.y * 0.5))
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _apply_lang() -> void:
	var d: Dictionary = T[lang]
	l_title.text = d["title"]
	l_tag.text = d["tag"]
	l_best.text = d["best"] % best
	b_play.text = d["play"]
	b_lang.text = d["lang"]
	b_snd.text = d["snd_on"] if not muted else d["snd_off"]
	l_hint.text = d["hint"]
	b_again.text = d["again"]
	b_menu.text = d["menu"]


func _toggle_lang() -> void:
	sfx.play("ui", -8)
	lang = "en" if lang == "ar" else "ar"
	_apply_lang()


func _toggle_snd() -> void:
	muted = not muted
	sfx.set_muted(muted)
	_apply_lang()
	if not muted:
		sfx.play("ui", -8)


func _to_menu() -> void:
	sfx.play("ui", -8)
	state = St.MENU
	field.stop()
	over.visible = false
	hud.visible = false
	menu.visible = true
	l_best.text = T[lang]["best"] % best


func _start() -> void:
	state = St.PLAY
	over_t = -1.0
	st_t = 0.0
	st_graze = 0
	menu.visible = false
	over.visible = false
	hud.visible = true
	hint_t = 3.2
	field.start_run()
	sfx.play("start", -10)


# ------------------------------------------------------------------- signals
func _on_graze(chain: int, _x: float) -> void:
	st_graze += 1
	sfx.play("graze", -7.0 + minf(float(chain), 8.0) * 0.7, 1.0 + minf(float(chain), 10.0) * 0.02)
	sfx.play("slow", -13.0, 1.0)
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(18)


func _on_death(reason: String) -> void:
	state = St.OVER
	over_t = 0.0
	sfx.play("death", -3.0)
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(120)
	hud.visible = false
	var dd := int(field.depth)
	if dd > best:
		best = dd
		_save()
	l_reason.text = T[lang]["touch"] if reason == "touch" else T[lang]["nerve"]
	l_reason.add_theme_color_override("font_color", C_HOT if reason == "touch" else Color(0.55, 0.85, 0.95))
	l_score.text = T[lang]["depth"] % dd
	l_bestline.text = T[lang]["newbest"] if dd >= best and dd > 0 else T[lang]["bestline"] % best
	l_chainline.text = T[lang]["chainline"] % field.best_chain


# -------------------------------------------------------------------- runtime
func _process(delta: float) -> void:
	if suicide_at > 0.0 and field.t > suicide_at:
		field.suicide = true
	if limit_s > 0.0 and field.t > limit_s:
		get_tree().quit()
	if state == St.PLAY:
		l_depth.text = T[lang]["depth"] % int(field.depth)
		var c: int = field.chain
		if c >= 2:
			l_chain.text = "x%d" % c
			l_chain.modulate.a = lerpf(l_chain.modulate.a, 1.0, 1.0 - exp(-12.0 * delta))
			var s: float = 1.0 + field.pop * 0.35
			l_chain.pivot_offset = Vector2(W * 0.5, 22)
			l_chain.scale = Vector2(s, s)
		else:
			l_chain.modulate.a = lerpf(l_chain.modulate.a, 0.0, 1.0 - exp(-10.0 * delta))
		if hint_t > 0.0:
			hint_t -= delta
			l_hint.modulate.a = clampf(hint_t, 0.0, 1.0) * 0.8
		else:
			l_hint.modulate.a = 0.0
		sfx.set_wind(clampf((field.scroll - 430.0) / 640.0, 0.0, 1.0))
	elif state == St.OVER:
		if over_t >= 0.0:
			over_t += delta
			if over_t > 0.85 and not over.visible:
				over.visible = true
			if quit_after and over_t > 5.0:
				get_tree().quit()
	if selftest:
		st_t += delta
		if state == St.OVER and over_t > 1.0:
			print("DEATH t=%.1f reason=%s grazes=%d chain=%d depth=%.0f" % [field.t, field.dead_reason, field.grazes, field.best_chain, field.depth])
			_start()
		if fmod(st_t, 5.0) < delta:
			print("t=%.1f depth=%.0f nerve=%.0f chain=%d grazes=%d hz=%d state=%d" % [
				field.t, field.depth, field.nerve, field.chain, field.grazes,
				Engine.get_frames_per_second(), field.state])
		if st_t > 40.0:
			print("SELFTEST END grazes=%d best_chain=%d depth=%.0f reason=%s" % [
				field.grazes, field.best_chain, field.depth, field.dead_reason])
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		if state == St.PLAY and not autopilot:
			field.px += event.relative.x * 1.15
	elif event is InputEventScreenTouch:
		if event.pressed:
			if state == St.MENU:
				_start()
			elif state == St.OVER and over.visible:
				_start()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_LEFT:
			field.px -= 45.0
		elif event.keycode == KEY_RIGHT:
			field.px += 45.0
		elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			if state != St.PLAY:
				_start()
		elif event.keycode == KEY_L:
			_toggle_lang()


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://brink.cfg") == OK:
		best = int(cf.get_value("game", "best", 0))
		lang = String(cf.get_value("game", "lang", "ar"))
		muted = bool(cf.get_value("game", "muted", false))


func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "best", best)
	cf.set_value("game", "lang", lang)
	cf.set_value("game", "muted", muted)
	cf.save("user://brink.cfg")
