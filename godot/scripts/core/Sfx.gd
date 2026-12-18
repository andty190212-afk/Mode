extends Node
## Процедурные звуки: всё синтезируется при запуске, без файлов.
## Копание — мягкий «земляной» хруст, без громких щелчков.

const RATE := 22050

var streams := {}            # имя -> Array[AudioStreamWAV] (варианты)
var pool3d: Array[AudioStreamPlayer3D] = []
var pool2d: Array[AudioStreamPlayer] = []
var next3d := 0
var next2d := 0
var music_player: AudioStreamPlayer
var wind_player: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var last_play := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 12345
	_setup_buses()
	_generate_all()
	for i in 28:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 14.0
		p.max_distance = 220.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.7
		add_child(p)
		pool3d.append(p)
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool2d.append(p)
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	music_player.stream = streams["music"][0]
	music_player.volume_db = -10.0
	add_child(music_player)
	wind_player = AudioStreamPlayer.new()
	wind_player.bus = "SFX"
	wind_player.stream = streams["wind"][0]
	wind_player.volume_db = -20.0
	add_child(wind_player)
	apply_volumes()

func start_ambience() -> void:
	if not music_player.playing:
		music_player.play()
	if not wind_player.playing:
		wind_player.play()

func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# лёгкая реверберация для «простора»
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.55
		rev.damping = 0.7
		rev.wet = 0.08
		rev.dry = 1.0
		AudioServer.add_bus_effect(sfx, rev)

func apply_volumes() -> void:
	var s: Dictionary = GameState.data["settings"]
	AudioServer.set_bus_volume_db(0, linear_to_db(max(float(s["master_volume"]), 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(max(float(s["music_volume"]), 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(max(float(s["sfx_volume"]), 0.0001)))

## Проиграть звук. pos — точка в мире (null — без позиции).
func play(sound: String, pos = null, volume_db := 0.0, pitch := 1.0, min_gap := 0.0) -> void:
	if not streams.has(sound):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if min_gap > 0.0 and now - float(last_play.get(sound, -10.0)) < min_gap:
		return
	last_play[sound] = now
	var variants: Array = streams[sound]
	var st: AudioStreamWAV = variants[rng.randi() % variants.size()]
	if pos is Vector3:
		var p := pool3d[next3d]
		next3d = (next3d + 1) % pool3d.size()
		p.stream = st
		p.global_position = pos
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()
	else:
		var p := pool2d[next2d]
		next2d = (next2d + 1) % pool2d.size()
		p.stream = st
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()

# ----------------------------------------------------------------------
# Синтез
# ----------------------------------------------------------------------
func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clamp(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

func _add(sound: String, samples: PackedFloat32Array, loop := false) -> void:
	if not streams.has(sound):
		streams[sound] = []
	streams[sound].append(_wav(samples, loop))

func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b

func _normalize(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in b:
		m = max(m, absf(v))
	var k := peak / m
	for i in b.size():
		b[i] *= k
	return b

func _generate_all() -> void:
	# --- копание: мягкий хруст земли (коричневый шум + редкие «крупинки»)
	for v in 5:
		var b := _buf(0.2)
		var lp := 0.0
		var lp2 := 0.0
		var cut := 0.06 + v * 0.012
		for i in b.size():
			var t := float(i) / RATE
			var env := minf(t / 0.006, 1.0) * exp(-t * (20.0 + v * 2.0))
			var n := rng.randf_range(-1, 1)
			if rng.randf() < 0.012:
				n *= 5.0  # крупинки
			lp += (n - lp) * cut
			lp2 += (lp - lp2) * cut * 1.5
			b[i] = lp2 * env
		_add("dig", _normalize(b, 0.55))
	# --- удар по камню: глухое «ток»
	for v in 3:
		var b := _buf(0.14)
		var lp := 0.0
		var f := 150.0 + v * 25.0
		for i in b.size():
			var t := float(i) / RATE
			lp += (rng.randf_range(-1, 1) - lp) * 0.25
			b[i] = (sin(TAU * f * t) * 0.8 + lp * 0.5) * exp(-t * 38.0)
		_add("hit", _normalize(b, 0.5))
	# --- звон по твёрдой руде
	for v in 2:
		var b := _buf(0.7)
		var parts := [[1250.0, 6.0, 1.0], [1830.0, 8.0, 0.6], [2710.0, 11.0, 0.4], [3950.0, 15.0, 0.25]]
		for i in b.size():
			var t := float(i) / RATE
			var s := 0.0
			for p in parts:
				s += sin(TAU * p[0] * (1.0 + v * 0.04) * t) * exp(-t * p[1]) * p[2]
			b[i] = s * minf(t / 0.002, 1.0)
		_add("clang", _normalize(b, 0.35))
	# --- подбор камня: мягкий «пуп»
	for v in 3:
		var b := _buf(0.07)
		var ph := 0.0
		for i in b.size():
			var t := float(i) / RATE
			var f := 420.0 + v * 60.0 + t * 5000.0
			ph += TAU * f / RATE
			b[i] = sin(ph) * sin(PI * t / 0.07)
		_add("pop", _normalize(b, 0.25))
	# --- продажа: россыпь монеток
	var coins := _buf(0.7)
	for k in 7:
		var start := int((0.03 + k * 0.07 + rng.randf() * 0.03) * RATE)
		var f := rng.randf_range(2000.0, 3000.0)
		for i in range(start, coins.size()):
			var t := float(i - start) / RATE
			coins[i] += (sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.76 * t)) * exp(-t * 18.0) * 0.5
	_add("sell", _normalize(coins, 0.45))
	# --- клик интерфейса
	var click := _buf(0.03)
	for i in click.size():
		var t := float(i) / RATE
		click[i] = sin(TAU * 1500.0 * t) * exp(-t * 180.0)
	_add("click", _normalize(click, 0.3))
	# --- покупка: два восходящих тона
	var buy := _buf(0.45)
	for i in buy.size():
		var t := float(i) / RATE
		var f := 660.0 if t < 0.12 else 990.0
		var tt := t if t < 0.12 else t - 0.12
		buy[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-tt * 9.0) * minf(tt / 0.005, 1.0)
	_add("buy", _normalize(buy, 0.4))
	# --- ошибка: низкий двойной тон
	var err := _buf(0.3)
	for i in err.size():
		var t := float(i) / RATE
		var f := 300.0 if t < 0.13 else 220.0
		err[i] = (sin(TAU * f * t) + 0.25 * sin(TAU * f * 3.0 * t)) * (0.6 + 0.4 * cos(t * 40.0)) * exp(-t * 6.0)
	_add("error", _normalize(err, 0.3))
	# --- свист (бросок, взмах)
	var wh := _buf(0.3)
	var bp1 := 0.0
	var bp2 := 0.0
	for i in wh.size():
		var t := float(i) / RATE
		var c := 0.05 + 0.25 * sin(PI * t / 0.3)
		bp1 += (rng.randf_range(-1, 1) - bp1) * c
		bp2 += (bp1 - bp2) * c
		wh[i] = (bp1 - bp2) * sin(PI * t / 0.3)
	_add("whoosh", _normalize(wh, 0.3))
	# --- пик камнеискателя
	var beep := _buf(0.07)
	for i in beep.size():
		var t := float(i) / RATE
		beep[i] = sin(TAU * 1100.0 * t) * sin(PI * t / 0.07)
	_add("beep", _normalize(beep, 0.35))
	# --- хрустальный звон (руда раскололась)
	for v in 2:
		var b := _buf(1.0)
		for k in 6:
			var start := int(rng.randf() * 0.12 * RATE)
			var f := rng.randf_range(1500.0, 4200.0)
			for i in range(start, b.size()):
				var t := float(i - start) / RATE
				b[i] += sin(TAU * f * t) * exp(-t * rng.randf_range(4.0, 7.0)) * 0.3
		_add("crystal", _normalize(b, 0.4))
	# --- взрыв (динамит, обвал)
	var boom := _buf(1.2)
	var lpb := 0.0
	var lpb2 := 0.0
	for i in boom.size():
		var t := float(i) / RATE
		lpb += (rng.randf_range(-1, 1) - lpb) * 0.05
		lpb2 += (lpb - lpb2) * 0.05
		boom[i] = (lpb2 * 3.0 + sin(TAU * (55.0 - t * 20.0) * t) * 0.6) * exp(-t * 3.5) * minf(t / 0.01, 1.0)
	_add("boom", _normalize(boom, 0.6))
	# --- шаг по траве (очень тихий)
	for v in 4:
		var b := _buf(0.09)
		var lp := 0.0
		for i in b.size():
			var t := float(i) / RATE
			lp += (rng.randf_range(-1, 1) - lp) * (0.08 + v * 0.02)
			b[i] = lp * exp(-t * 45.0) * minf(t / 0.004, 1.0)
		_add("step", _normalize(b, 0.18))
	# --- прыжок
	var jump := _buf(0.12)
	var phj := 0.0
	for i in jump.size():
		var t := float(i) / RATE
		phj += TAU * (250.0 + t * 1800.0) / RATE
		jump[i] = sin(phj) * sin(PI * t / 0.12) * 0.5
	_add("jump", _normalize(jump, 0.15))
	# --- фанфары (камешек, большие события)
	var fan := _buf(1.6)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for k in notes.size():
		var start := int(k * 0.13 * RATE)
		for i in range(start, fan.size()):
			var t := float(i - start) / RATE
			var f: float = notes[k]
			var tri := asin(sin(TAU * f * t)) * 0.6366
			fan[i] += (tri * 0.6 + sin(TAU * f * 2.0 * t) * 0.2) * exp(-t * (2.2 if k == notes.size() - 1 else 5.0)) * minf(t / 0.01, 1.0)
	_add("fanfare", _normalize(fan, 0.45))
	# --- «пуф» (подделка)
	var puff := _buf(0.5)
	var lpp := 0.0
	for i in puff.size():
		var t := float(i) / RATE
		lpp += (rng.randf_range(-1, 1) - lpp) * 0.12
		puff[i] = lpp * exp(-t * 7.0) * minf(t / 0.02, 1.0)
	_add("puff", _normalize(puff, 0.35))
	# --- ква!
	var frog := _buf(0.25)
	var phf := 0.0
	for i in frog.size():
		var t := float(i) / RATE
		phf += TAU * (180.0 + 120.0 * sin(PI * t / 0.25)) / RATE
		frog[i] = (sin(phf) + 0.5 * sin(phf * 3.0) + 0.3 * sin(phf * 5.0)) * sin(PI * t / 0.25)
	_add("frog", _normalize(frog, 0.35))
	# --- ветер (петля)
	var wind := _buf(6.0)
	var wl := 0.0
	var wl2 := 0.0
	for i in wind.size():
		var t := float(i) / RATE
		var c := 0.012 + 0.008 * sin(TAU * t / 6.0) + 0.004 * sin(TAU * t * 2.0 / 6.0)
		wl += (rng.randf_range(-1, 1) - wl) * c
		wl2 += (wl - wl2) * c
		wind[i] = wl2 * (0.7 + 0.3 * sin(TAU * t / 3.0))
	# плавная склейка петли
	var fade := int(0.3 * RATE)
	for i in fade:
		var k := float(i) / fade
		wind[i] = wind[i] * k + wind[wind.size() - fade + i] * (1.0 - k)
	wind.resize(wind.size() - fade)
	_add("wind", _normalize(wind, 0.5), true)
	_add("music", _make_music(), true)

## Спокойная музыка: мягкие аккорды и редкая мелодия (пентатоника), петля ~19 с
func _make_music() -> PackedFloat32Array:
	var bpm := 76.0
	var beat := 60.0 / bpm
	var chords := [[261.63, 329.63, 392.0], [220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [196.0, 246.94, 293.66]]
	var bars := chords.size() * 1
	var bar_len := beat * 6.0
	var b := _buf(bars * bar_len)
	var penta := [523.25, 587.33, 659.25, 783.99, 880.0]
	var mrng := RandomNumberGenerator.new()
	mrng.seed = 777
	for c in chords.size():
		var start := int(c * bar_len * RATE)
		var length := int(bar_len * RATE)
		for f in chords[c]:
			for i in length + int(0.8 * RATE):
				var idx := (start + i) % b.size()
				var t := float(i) / RATE
				var env := minf(t / 1.2, 1.0) * (1.0 if t < bar_len else maxf(1.0 - (t - bar_len) / 0.8, 0.0))
				var s := sin(TAU * f * 0.5 * t) * 0.5 + sin(TAU * f * t) * 0.25 + sin(TAU * f * 1.003 * t) * 0.15
				b[idx] += s * env * 0.18
		# мелодия: несколько нот-«капель»
		for k in 6:
			if mrng.randf() < 0.55:
				var nstart := start + int(k * beat * RATE)
				var nf: float = penta[mrng.randi() % penta.size()]
				for i in int(1.4 * RATE):
					var idx := (nstart + i) % b.size()
					var t := float(i) / RATE
					b[idx] += (sin(TAU * nf * t) + 0.2 * sin(TAU * nf * 2.0 * t)) * exp(-t * 3.0) * minf(t / 0.008, 1.0) * 0.12
	return _normalize(b, 0.4)
