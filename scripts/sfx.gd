extends Node

var players: Array = []
var streams := {}
var muted := false
var loop_player: AudioStreamPlayer
var loop_vol := -30.0


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	for n in ["graze", "slow", "death", "start", "ui", "wind"]:
		var path := "res://audio/%s.wav" % n
		if ResourceLoader.exists(path):
			var s = load(path)
			if n == "wind" and s is AudioStreamWAV:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_begin = 0
				s.loop_end = int(s.get_length() * s.mix_rate)
			streams[n] = s
	loop_player = AudioStreamPlayer.new()
	add_child(loop_player)
	if streams.has("wind"):
		loop_player.stream = streams["wind"]
		loop_player.volume_db = -40.0
		loop_player.play()


func set_muted(m: bool) -> void:
	muted = m
	if m:
		loop_player.volume_db = -80.0
	else:
		loop_player.volume_db = loop_vol


func set_wind(v: float) -> void:
	loop_vol = lerpf(-34.0, -13.0, clampf(v, 0.0, 1.0))
	if not muted:
		loop_player.volume_db = loop_vol


func play(n: String, vol_db := 0.0, pitch := 1.0) -> void:
	if muted or not streams.has(n):
		return
	var p: AudioStreamPlayer = null
	for q in players:
		if not q.playing:
			p = q
			break
	if p == null:
		p = players[0]
	p.stream = streams[n]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()
