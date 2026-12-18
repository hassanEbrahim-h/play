extends Node2D
## NEON SURGE - arcade twin-stick survival shooter (Godot 4.x)
## Move: WASD / Arrows | Aim: Mouse | Shoot: Hold Left Click | Dash: Space / Shift / Right Click
## Pause: P / Esc | Fullscreen: F11

const W := 1280.0
const H := 720.0
const MENU := 0
const PLAY := 1
const PAUSE := 2
const OVER := 3
const SELECT := 4
const SHOP := 5
const DASH_CD := 0.9

var state: int = MENU
var selected_character := 0
var coins := 0
var total_kills := 0
var stage := 1
var upgrade_damage := 0
var upgrade_health := 0
var upgrade_speed := 0
var player_damage := 1
var player_speed := 330.0
var touch_move := Vector2.ZERO
var touch_aim := Vector2.ZERO
var touch_shoot := false
var touch_dash := false
var touch_move_id := -1
var touch_aim_id := -1
var time := 0.0
var shake := 0.0
var flash := 0.0
var flash_col := Color(1, 0.1, 0.1)
var over_at := 0.0

var score := 0
var high := 0
var new_high := false
var combo := 0
var combo_timer := 0.0

var wave := 0
var wave_delay := 1.0
var banner := 0.0
var banner_text := ""
var spawn_queue: Array = []
var spawn_cd := 0.0

var ppos := Vector2(W / 2.0, H / 2.0)
var pvel := Vector2.ZERO
var pangle := 0.0
var php := 3
var pinv := 0.0
var pdash := 0.0
var pdash_cd := 0.0
var pdash_dir := Vector2.RIGHT
var pfire := 0.0
var p_triple := 0.0
var p_rapid := 0.0
var p_shield := 0.0
var character_colors := [Color(0.3, 1, 1), Color(1, 0.35, 0.8), Color(1, 0.8, 0.2), Color(0.45, 1, 0.45)]
var character_names := ["VOLT", "PULSE", "NOVA", "GHOST"]

var bullets: Array = []
var ebullets: Array = []
var enemies: Array = []
var parts: Array = []
var pickups: Array = []
var texts: Array = []
var rings: Array = []
var stars: Array = []

var sfx := {}
var players: Array = []
var pidx := 0


# ------------------------------------------------------------------ setup

func _ready() -> void:
	randomize()
	load_high()
	build_audio()
	setup_glow()
	for i in 90:
		stars.append({"p": Vector2(randf() * W, randf() * H), "s": randf_range(0.5, 2.0), "ph": randf() * TAU})


func setup_glow() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	we.environment = env
	add_child(we)


func load_high() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://neon_surge.cfg") == OK:
		high = int(cfg.get_value("s", "high", 0))
		coins = int(cfg.get_value("s", "coins", 0))
		upgrade_damage = int(cfg.get_value("s", "damage", 0))
		upgrade_health = int(cfg.get_value("s", "health", 0))
		upgrade_speed = int(cfg.get_value("s", "speed", 0))
		selected_character = int(cfg.get_value("s", "character", 0))


func save_high() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("s", "high", high)
	cfg.set_value("s", "coins", coins)
	cfg.set_value("s", "damage", upgrade_damage)
	cfg.set_value("s", "health", upgrade_health)
	cfg.set_value("s", "speed", upgrade_speed)
	cfg.set_value("s", "character", selected_character)
	cfg.save("user://neon_surge.cfg")


# ------------------------------------------------------------------ audio

func make_tone(freq: float, dur: float, vol: float, slide: float, noise: bool) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var k := float(i) / float(n)
		phase += TAU * (freq + slide * k) / float(rate)
		var s := sin(phase)
		if noise:
			lp = lerpf(lp, randf() * 2.0 - 1.0, 0.3)
			s = lp * 2.0
		s = clampf(s * vol * (1.0 - k), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


func build_audio() -> void:
	sfx["shoot"] = make_tone(900.0, 0.07, 0.10, -500.0, false)
	sfx["hit"] = make_tone(300.0, 0.06, 0.20, -150.0, true)
	sfx["boom"] = make_tone(110.0, 0.35, 0.50, -60.0, true)
	sfx["dash"] = make_tone(300.0, 0.16, 0.20, 900.0, false)
	sfx["pickup"] = make_tone(500.0, 0.25, 0.25, 700.0, false)
	sfx["hurt"] = make_tone(180.0, 0.40, 0.50, -120.0, true)
	sfx["wave"] = make_tone(330.0, 0.50, 0.25, 330.0, false)
	for i in 10:
		var ap := AudioStreamPlayer.new()
		add_child(ap)
		players.append(ap)


func play(snd: String) -> void:
	if not sfx.has(snd):
		return
	var ap: AudioStreamPlayer = players[pidx]
	pidx = (pidx + 1) % players.size()
	ap.stream = sfx[snd]
	ap.play()


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position * Vector2(W, H) / get_viewport_rect().size

		if event.pressed:
			if state == MENU:
				handle_menu_click(pos)
			elif state == OVER and time - over_at > 0.6:
				start_game()
			elif state == SELECT:
				handle_select_click(pos)
			elif state == SHOP:
				handle_shop_click(pos)
			elif state == PLAY:
				if pos.x < W * 0.48:
					touch_move_id = event.index
					touch_move = pos
				else:
					touch_aim_id = event.index
					touch_aim = pos
					touch_shoot = true
					if pos.x > W - 150.0 and pos.y > H - 150.0:
						touch_dash = true
		else:
			if event.index == touch_move_id:
				touch_move_id = -1
				touch_move = Vector2.ZERO

			if event.index == touch_aim_id:
				touch_aim_id = -1
				touch_shoot = false
				touch_dash = false

	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		var drag_pos: Vector2 = drag_event.position * Vector2(W, H) / get_viewport_rect().size

		if drag_event.index == touch_move_id:
			touch_move = drag_pos
		elif drag_event.index == touch_aim_id:
			touch_aim = drag_pos

	elif event is InputEventKey:
		var k := event as InputEventKey

		if k.pressed and not k.echo:
			match k.physical_keycode:
				KEY_ENTER, KEY_KP_ENTER:
					if state == MENU or (state == OVER and time - over_at > 0.6):
						start_game()
					elif state == SELECT:
						start_game()

				KEY_R:
					if state == PAUSE or (state == OVER and time - over_at > 0.6):
						start_game()

				KEY_TAB:
					if state == MENU:
						state = SELECT
					elif state == SELECT or state == SHOP:
						state = MENU

				KEY_P, KEY_ESCAPE:
					if state == PLAY:
						state = PAUSE
					elif state == PAUSE:
						state = PLAY

				KEY_F11:
					if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
					else:
						DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton

		if m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
			var pos := get_global_mouse_position()

			if state == MENU:
				handle_menu_click(pos)
			elif state == SELECT:
				handle_select_click(pos)
			elif state == SHOP:
				handle_shop_click(pos)
			elif state == OVER and time - over_at > 0.6:
				start_game()
			elif state == PAUSE:
				state = PLAY


func handle_menu_click(pos: Vector2) -> void:
	if pos.x < 420.0 or pos.x > 860.0:
		return
	if pos.y >= 360.0 and pos.y < 430.0:
		start_game()
	elif pos.y >= 445.0 and pos.y < 515.0:
		state = SELECT
	elif pos.y >= 530.0 and pos.y < 600.0:
		state = SHOP


func handle_select_click(pos: Vector2) -> void:
	if pos.x < 250.0 and pos.y < 120.0:
		state = MENU
	elif pos.y > 250.0 and pos.y < 510.0:
		selected_character = clampi(int((pos.x - 160.0) / 240.0), 0, 3)
		save_high()
	elif pos.y >= 560.0:
		start_game()


func handle_shop_click(pos: Vector2) -> void:
	if pos.x < 250.0 and pos.y < 120.0:
		state = MENU
		return
	if pos.y > 220.0 and pos.y < 330.0:
		var cost := 100 + upgrade_damage * 100
		if coins >= cost and upgrade_damage < 5:
			coins -= cost
			upgrade_damage += 1
	elif pos.y >= 330.0 and pos.y < 440.0:
		var cost := 100 + upgrade_health * 100
		if coins >= cost and upgrade_health < 5:
			coins -= cost
			upgrade_health += 1
	elif pos.y >= 440.0 and pos.y < 550.0:
		var cost := 100 + upgrade_speed * 100
		if coins >= cost and upgrade_speed < 5:
			coins -= cost
			upgrade_speed += 1
	save_high()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == PLAY:
		state = PAUSE


# ------------------------------------------------------------------ game flow

func start_game() -> void:
	state = PLAY
	score = 0
	combo = 0
	combo_timer = 0.0
	wave = 0
	php = 3 + upgrade_health
	player_damage = 1 + upgrade_damage
	player_speed = 330.0 + upgrade_speed * 22.0
	stage = 1
	pinv = 1.0
	ppos = Vector2(W / 2.0, H / 2.0)
	pvel = Vector2.ZERO
	p_triple = 0.0
	p_rapid = 0.0
	p_shield = 0.0
	pdash = 0.0
	pdash_cd = 0.0
	pfire = 0.0
	bullets.clear()
	ebullets.clear()
	enemies.clear()
	parts.clear()
	pickups.clear()
	texts.clear()
	rings.clear()
	spawn_queue.clear()
	new_high = false
	wave_delay = 1.0
	banner = 0.0


func next_wave() -> void:
	wave += 1
	stage = int((wave - 1) / 5) + 1
	banner = 2.0
	spawn_queue.clear()
	if wave % 5 == 0:
		banner_text = "WARNING  -  BOSS"
		spawn_queue.append("boss")
		for i in 4:
			spawn_queue.append("chaser")
	else:
		banner_text = "WAVE %d" % wave
		var budget := 5 + wave * 3
		while budget > 0:
			var r := randf()
			if wave >= 6 and r < 0.12 and budget >= 6:
				spawn_queue.append("tank")
				budget -= 6
			elif wave >= 4 and r < 0.3 and budget >= 3:
				spawn_queue.append("splitter")
				budget -= 3
			elif wave >= 2 and r < 0.5 and budget >= 2:
				spawn_queue.append("shooter")
				budget -= 2
			else:
				spawn_queue.append("chaser")
				budget -= 1
	if wave % 3 == 0 and php < 5:
		spawn_pickup(Vector2(W / 2.0, H / 2.0), "heart")
	spawn_cd = 0.5
	play("wave")


func game_over() -> void:
	state = OVER
	over_at = time
	burst(ppos, Color(0.3, 1, 1), 80, 500.0)
	rings.append({"pos": ppos, "r": 10.0, "max": 200.0, "life": 0.6, "t": 0.0, "col": Color(0.3, 1, 1)})
	shake = 30.0
	if score > high:
		high = score
		new_high = true
	save_high()


# ------------------------------------------------------------------ update

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	time += delta
	shake = move_toward(shake, 0.0, delta * 45.0)
	if state == PLAY:
		update_game(delta)
	else:
		update_fx(delta)
	if state == PLAY:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	queue_redraw()


func update_game(delta: float) -> void:
	update_player(delta)
	update_bullets(delta)
	update_enemies(delta)
	update_pickups(delta)
	update_fx(delta)
	if combo > 0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo = 0
	banner = maxf(0.0, banner - delta)
	if spawn_queue.size() > 0:
		spawn_cd -= delta
		if spawn_cd <= 0.0:
			var kind: String = spawn_queue.pop_front()
			enemies.append(make_enemy(kind, rand_spawn_pos(), false))
			spawn_cd = maxf(0.25, 0.9 - wave * 0.04)
	elif enemies.is_empty():
		wave_delay -= delta
		if wave_delay <= 0.0:
			next_wave()
			wave_delay = 1.8


func update_player(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	dir = dir.normalized()

	if touch_aim_id >= 0:
		pangle = (touch_aim - ppos).angle()
	else:
		pangle = (get_global_mouse_position() - ppos).angle()
	pinv = maxf(0.0, pinv - delta)
	pdash_cd = maxf(0.0, pdash_cd - delta)
	p_triple = maxf(0.0, p_triple - delta)
	p_rapid = maxf(0.0, p_rapid - delta)
	p_shield = maxf(0.0, p_shield - delta)

	var dash_key := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or touch_dash
	if dash_key and pdash <= 0.0 and pdash_cd <= 0.0:
		pdash = 0.16
		pdash_cd = DASH_CD
		if dir != Vector2.ZERO:
			pdash_dir = dir
		else:
			pdash_dir = Vector2.from_angle(pangle)
		play("dash")
		burst(ppos, Color(0.3, 1, 1), 14, 200.0)

	if pdash > 0.0:
		pdash -= delta
		pvel = pdash_dir * 1000.0
		parts.append({"pos": ppos, "vel": Vector2.ZERO, "life": 0.3, "max": 0.3, "col": Color(0.3, 1, 1), "size": 9.0})
	else:
		if touch_move_id >= 0:
			var joy := touch_move - Vector2(130.0, H - 145.0)
			if joy.length() > 22.0:
				dir = joy.normalized()
		pvel = pvel.lerp(dir * player_speed, minf(1.0, delta * 12.0))

	ppos += pvel * delta
	ppos.x = clampf(ppos.x, 20.0, W - 20.0)
	ppos.y = clampf(ppos.y, 20.0, H - 20.0)

	pfire -= delta
	var shooting := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_J) or touch_shoot
	if shooting and pfire <= 0.0:
		if p_rapid > 0.0:
			pfire = 0.07
		else:
			pfire = 0.15
		fire_player()


func fire_player() -> void:
	var angs: Array = [0.0]
	if p_triple > 0.0:
		angs = [-0.2, 0.0, 0.2]
	for a in angs:
		var d := Vector2.from_angle(pangle + a)
		bullets.append({"pos": ppos + d * 22.0, "vel": d * 900.0, "life": 1.2, "damage": player_damage})
	play("shoot")


func hurt_player() -> void:
	if pinv > 0.0 or pdash > 0.0:
		return
	if p_shield > 0.0:
		p_shield = 0.0
		pinv = 0.8
		burst(ppos, Color(0.4, 0.8, 1), 30, 300.0)
		rings.append({"pos": ppos, "r": 20.0, "max": 90.0, "life": 0.4, "t": 0.0, "col": Color(0.4, 0.8, 1)})
		shake = 10.0
		play("hit")
		return
	php -= 1
	pinv = 1.6
	shake = 22.0
	flash = 0.6
	flash_col = Color(1, 0.1, 0.1)
	combo = 0
	burst(ppos, Color(0.3, 1, 1), 40, 400.0)
	play("hurt")
	if php <= 0:
		game_over()


func update_bullets(delta: float) -> void:
	for b in bullets:
		b["pos"] += b["vel"] * delta
		b["life"] -= delta
	for b in bullets:
		if b["life"] <= 0.0:
			continue
		for e in enemies:
			if e["spawn"] > 0.0 or e.get("dead", false):
				continue
			if b["pos"].distance_to(e["pos"]) < e["r"] + 5.0:
				b["life"] = 0.0
				damage_enemy(e, int(b.get("damage", 1)), true)
				break
	bullets = bullets.filter(func(b): return b["life"] > 0.0 and in_bounds(b["pos"]))

	for b in ebullets:
		b["pos"] += b["vel"] * delta
		b["life"] -= delta
		if b["life"] > 0.0 and state == PLAY and pdash <= 0.0 and pinv <= 0.0:
			if b["pos"].distance_to(ppos) < 14.0:
				b["life"] = 0.0
				hurt_player()
	ebullets = ebullets.filter(func(b): return b["life"] > 0.0 and in_bounds(b["pos"]))


func in_bounds(p: Vector2) -> bool:
	return p.x > -30.0 and p.x < W + 30.0 and p.y > -30.0 and p.y < H + 30.0


# ------------------------------------------------------------------ enemies

func make_enemy(kind: String, pos: Vector2, instant: bool) -> Dictionary:
	var e: Dictionary = {
		"kind": kind, "pos": pos, "vel": Vector2.ZERO, "ang": 0.0,
		"cd": randf_range(0.8, 1.8), "cd2": 3.0, "cd3": 4.0,
		"flash": 0.0, "t": 0.0,
		"spawn": 0.0 if instant else 0.7,
	}
	match kind:
		"chaser":
			e["hp"] = 1
			e["r"] = 14.0
			e["speed"] = minf(120.0 + wave * 6.0, 240.0)
			e["pts"] = 10
			e["col"] = Color(1, 0.25, 0.35)
			e["sides"] = 3
		"mini":
			e["hp"] = 1
			e["r"] = 9.0
			e["speed"] = 230.0
			e["pts"] = 5
			e["col"] = Color(1, 0.6, 0.2)
			e["sides"] = 3
		"splitter":
			e["hp"] = 3
			e["r"] = 22.0
			e["speed"] = 95.0
			e["pts"] = 20
			e["col"] = Color(1, 0.6, 0.2)
			e["sides"] = 4
		"shooter":
			e["hp"] = 2
			e["r"] = 16.0
			e["speed"] = 120.0
			e["pts"] = 25
			e["col"] = Color(0.9, 0.3, 1)
			e["sides"] = 4
		"tank":
			e["hp"] = 8
			e["r"] = 28.0
			e["speed"] = 60.0
			e["pts"] = 50
			e["col"] = Color(1, 0.9, 0.2)
			e["sides"] = 6
		"boss":
			e["hp"] = 100 + wave * 8
			e["r"] = 60.0
			e["speed"] = 70.0
			e["pts"] = 500
			e["col"] = Color(1, 0.2, 0.6)
			e["sides"] = 8
	e["maxhp"] = e["hp"]
	return e


func rand_spawn_pos() -> Vector2:
	var p := Vector2.ZERO
	for i in 12:
		p = Vector2(randf_range(60.0, W - 60.0), randf_range(60.0, H - 60.0))
		if p.distance_to(ppos) > 300.0:
			break
	return p


func enemy_shoot(pos: Vector2, dir: Vector2, speed: float) -> void:
	ebullets.append({"pos": pos + dir * 20.0, "vel": dir * speed, "life": 6.0})


func update_enemies(delta: float) -> void:
	for e in enemies:
		if e.get("dead", false):
			continue
		e["flash"] = maxf(0.0, e["flash"] - delta)
		e["t"] += delta
		if e["spawn"] > 0.0:
			e["spawn"] -= delta
			continue
		var to_p: Vector2 = ppos - e["pos"]
		var dist := to_p.length()
		var dir := to_p.normalized()
		var move := Vector2.ZERO
		match e["kind"]:
			"chaser", "mini":
				move = dir * e["speed"]
				e["ang"] = dir.angle()
			"splitter":
				move = dir * e["speed"]
				e["ang"] += delta * 2.0
			"shooter":
				var want := 0.0
				if dist > 380.0:
					want = 1.0
				elif dist < 260.0:
					want = -1.0
				move = dir * want * e["speed"] + dir.orthogonal() * 60.0 * sin(e["t"])
				e["ang"] = dir.angle()
				e["cd"] -= delta
				if e["cd"] <= 0.0:
					e["cd"] = randf_range(1.4, 2.2)
					enemy_shoot(e["pos"], dir, 300.0)
			"tank":
				move = dir * e["speed"]
				e["ang"] += delta
				e["cd"] -= delta
				if e["cd"] <= 0.0:
					e["cd"] = 2.4
					for a in [-0.3, 0.0, 0.3]:
						enemy_shoot(e["pos"], dir.rotated(a), 240.0)
			"boss":
				var orbit := Vector2(W / 2.0 + cos(e["t"] * 0.5) * 350.0, H / 2.0 + sin(e["t"] * 0.7) * 160.0)
				move = (orbit - e["pos"]) * 1.2
				e["ang"] += delta * 0.8
				var rage := 1.0
				if e["hp"] < e["maxhp"] * 0.5:
					rage = 0.55
				e["cd"] -= delta
				e["cd2"] -= delta
				e["cd3"] -= delta
				if e["cd"] <= 0.0:
					e["cd"] = 2.2 * rage
					for i in 18:
						enemy_shoot(e["pos"], Vector2.from_angle(TAU * i / 18.0 + e["t"]), 220.0)
					play("hit")
				if e["cd2"] <= 0.0:
					e["cd2"] = 1.4 * rage
					for a in [-0.4, -0.2, 0.0, 0.2, 0.4]:
						enemy_shoot(e["pos"], dir.rotated(a), 330.0)
				if e["cd3"] <= 0.0:
					e["cd3"] = 5.0 * rage
					enemies.append(make_enemy("chaser", e["pos"], true))
		e["vel"] = e["vel"].lerp(Vector2.ZERO, minf(1.0, delta * 5.0))
		var np: Vector2 = e["pos"] + (move + e["vel"]) * delta
		np.x = clampf(np.x, 10.0, W - 10.0)
		np.y = clampf(np.y, 10.0, H - 10.0)
		e["pos"] = np

		if dist < e["r"] + 12.0 and state == PLAY:
			if pinv <= 0.0 and pdash <= 0.0:
				hurt_player()
				e["vel"] = -dir * 450.0
				if e["kind"] != "boss":
					damage_enemy(e, 1, true)
	enemies = enemies.filter(func(en): return not en.get("dead", false))


func damage_enemy(e: Dictionary, dmg: int, allow_split: bool) -> void:
	e["hp"] -= dmg
	e["flash"] = 0.08
	if e["hp"] > 0:
		play("hit")
		burst(e["pos"], e["col"], 4, 140.0)
		return
	e["dead"] = true
	combo += 1
	combo_timer = 3.0
	var mult := 1 + mini(combo / 5, 9)
	var gain: int = e["pts"] * mult
	score += gain
	coins += maxi(1, int(e["pts"] / 10))
	total_kills += 1
	add_text(e["pos"], "+%d" % gain, e["col"])
	burst(e["pos"], e["col"], 18 + int(e["r"]), 280.0)
	var r: float = e["r"]
	rings.append({"pos": e["pos"], "r": r, "max": r * 3.0, "life": 0.35, "t": 0.0, "col": e["col"]})
	shake = maxf(shake, 4.0 + r * 0.15)
	play("boom")
	if e["kind"] == "splitter" and allow_split:
		for i in 3:
			var a := TAU * i / 3.0
			var m := make_enemy("mini", e["pos"] + Vector2.from_angle(a) * 12.0, true)
			m["vel"] = Vector2.from_angle(a) * 300.0
			enemies.append(m)
	if e["kind"] == "boss":
		banner = 2.5
		banner_text = "BOSS DESTROYED"
		shake = 35.0
		flash = 0.7
		flash_col = Color(1, 1, 1)
		ebullets.clear()
		for i in 3:
			spawn_pickup(e["pos"] + Vector2.from_angle(TAU * i / 3.0) * 50.0, pick_kind())
	elif e["kind"] != "mini" and randf() < 0.09:
		spawn_pickup(e["pos"], pick_kind())


# ------------------------------------------------------------------ pickups

func pick_kind() -> String:
	var r := randf()
	if r < 0.3:
		return "triple"
	if r < 0.6:
		return "rapid"
	if r < 0.8:
		return "shield"
	if r < 0.88:
		return "nuke"
	return "heart"


func spawn_pickup(pos: Vector2, kind: String) -> void:
	pickups.append({"pos": pos, "kind": kind, "life": 10.0, "t": 0.0})


func update_pickups(delta: float) -> void:
	for p in pickups:
		p["t"] += delta
		p["life"] -= delta
		if p["pos"].distance_to(ppos) < 30.0:
			p["life"] = 0.0
			collect(p["kind"])
	pickups = pickups.filter(func(p): return p["life"] > 0.0)


func collect(kind: String) -> void:
	play("pickup")
	burst(ppos, pickup_color(kind), 20, 250.0)
	match kind:
		"triple":
			p_triple = 10.0
			add_text(ppos, "TRIPLE SHOT", pickup_color(kind))
		"rapid":
			p_rapid = 8.0
			add_text(ppos, "RAPID FIRE", pickup_color(kind))
		"shield":
			p_shield = 12.0
			add_text(ppos, "SHIELD", pickup_color(kind))
		"heart":
			php = mini(php + 1, 5)
			add_text(ppos, "+1 LIFE", pickup_color(kind))
		"nuke":
			nuke()


func nuke() -> void:
	flash = 0.9
	flash_col = Color(1, 1, 1)
	shake = 30.0
	play("boom")
	rings.append({"pos": ppos, "r": 10.0, "max": 900.0, "life": 0.7, "t": 0.0, "col": Color(1, 0.4, 0.3)})
	for e in enemies:
		if e.get("dead", false):
			continue
		if e["kind"] == "boss":
			damage_enemy(e, 25, false)
		else:
			damage_enemy(e, 9999, false)
	ebullets.clear()


func pickup_color(kind: String) -> Color:
	match kind:
		"triple":
			return Color(0.3, 1, 1)
		"rapid":
			return Color(1, 0.9, 0.2)
		"shield":
			return Color(0.4, 0.6, 1)
		"nuke":
			return Color(1, 0.3, 0.3)
	return Color(0.3, 1, 0.4)


func pickup_label(kind: String) -> String:
	match kind:
		"triple":
			return "3x"
		"rapid":
			return ">>"
		"shield":
			return "S"
		"nuke":
			return "N"
	return "+"


# ------------------------------------------------------------------ fx

func burst(pos: Vector2, col: Color, n: int, speed: float) -> void:
	if parts.size() > 700:
		return
	for i in n:
		var a := randf() * TAU
		var s := randf_range(0.2, 1.0) * speed
		var l := randf_range(0.3, 0.8)
		parts.append({"pos": pos, "vel": Vector2.from_angle(a) * s, "life": l, "max": l, "col": col, "size": randf_range(1.5, 3.5)})


func add_text(pos: Vector2, s: String, col: Color) -> void:
	texts.append({"pos": pos + Vector2(0, -20), "s": s, "life": 0.9, "col": col})


func update_fx(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 2.0)
	for p in parts:
		p["pos"] += p["vel"] * delta
		p["vel"] *= 1.0 - minf(1.0, delta * 2.5)
		p["life"] -= delta
	parts = parts.filter(func(p): return p["life"] > 0.0)
	for r in rings:
		r["t"] += delta
	rings = rings.filter(func(r): return r["t"] < r["life"])
	for tx in texts:
		tx["pos"] += Vector2(0, -45.0 * delta)
		tx["life"] -= delta
	texts = texts.filter(func(tx): return tx["life"] > 0.0)


# ------------------------------------------------------------------ drawing helpers

func neon_pts(pts: PackedVector2Array, col: Color, w: float, fill: float) -> void:
	var p := pts.duplicate()
	if fill > 0.0:
		draw_colored_polygon(p, Color(col.r, col.g, col.b, fill))
	p.append(p[0])
	draw_polyline(p, Color(col.r, col.g, col.b, 0.10), w * 6.0, true)
	draw_polyline(p, Color(col.r, col.g, col.b, 0.22), w * 3.0, true)
	draw_polyline(p, col, w, true)


func neon_poly(c: Vector2, ang: float, r: float, sides: int, col: Color, w: float, fill: float) -> void:
	var pts := PackedVector2Array()
	for i in sides:
		pts.append(c + Vector2.from_angle(ang + TAU * float(i) / float(sides)) * r)
	neon_pts(pts, col, w, fill)


func neon_circle(c: Vector2, r: float, col: Color, w: float) -> void:
	draw_arc(c, r, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.12), w * 6.0, true)
	draw_arc(c, r, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.25), w * 3.0, true)
	draw_arc(c, r, 0.0, TAU, 40, col, w, true)


func text_c(pos: Vector2, s: String, size: int, col: Color, glow: bool = false) -> void:
	var f: Font = ThemeDB.fallback_font
	var base := pos + Vector2(-400.0, size * 0.35)
	if glow:
		var g := Color(col.r, col.g, col.b, col.a * 0.25)
		for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_string(f, base + o, s, HORIZONTAL_ALIGNMENT_CENTER, 800.0, size, g)
	draw_string(f, base, s, HORIZONTAL_ALIGNMENT_CENTER, 800.0, size, col)


func text_l(pos: Vector2, s: String, size: int, col: Color) -> void:
	var f: Font = ThemeDB.fallback_font
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, col)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var off := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	draw_set_transform(off, 0.0, Vector2.ONE)
	draw_background()
	if state != MENU:
		draw_world()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_ui()


func draw_background() -> void:
	draw_rect(Rect2(-60, -60, W + 120, H + 120), Color(0.02, 0.02, 0.05))
	var pulse := 0.5 + 0.5 * sin(time * 2.0)
	var stage_colors := [Color(0.2, 0.5, 1.0), Color(0.9, 0.25, 0.7), Color(0.3, 1.0, 0.55), Color(1.0, 0.55, 0.2), Color(0.55, 0.4, 1.0)]
	var theme_col: Color = stage_colors[(maxi(stage, 1) - 1) % stage_colors.size()]
	var gc := Color(theme_col.r, theme_col.g, theme_col.b, 0.05 + 0.03 * pulse)
	var x := 0.0
	while x <= W:
		draw_line(Vector2(x, 0), Vector2(x, H), gc, 1.0)
		x += 64.0
	var y := 0.0
	while y <= H:
		draw_line(Vector2(0, y), Vector2(W, y), gc, 1.0)
		y += 64.0
	for s in stars:
		var a: float = 0.25 + 0.25 * sin(time * 1.5 + s["ph"])
		draw_circle(s["p"], s["s"], Color(0.7, 0.8, 1.0, a))
	if state == PLAY:
		draw_circle(ppos, 170.0, Color(0.2, 0.6, 1.0, 0.03))
	var border := PackedVector2Array([Vector2(8, 8), Vector2(W - 8, 8), Vector2(W - 8, H - 8), Vector2(8, H - 8)])
	neon_pts(border, Color(0.2, 0.6, 1.0, 0.8), 2.0, 0.0)


func draw_world() -> void:
	# pickups
	for pk in pickups:
		var c := pickup_color(pk["kind"])
		var bob := sin(pk["t"] * 4.0) * 4.0
		var pos: Vector2 = pk["pos"] + Vector2(0, bob)
		if pk["life"] < 3.0 and int(time * 10.0) % 2 == 0:
			continue
		neon_circle(pos, 14.0, c, 2.0)
		text_c(pos, pickup_label(pk["kind"]), 16, c)

	# rings
	for r in rings:
		var k: float = r["t"] / r["life"]
		var rad: float = lerpf(r["r"], r["max"], k)
		var c: Color = r["col"]
		draw_arc(r["pos"], rad, 0.0, TAU, 48, Color(c.r, c.g, c.b, 1.0 - k), 3.0, true)

	# enemies
	for e in enemies:
		var c: Color = e["col"]
		var pos: Vector2 = e["pos"]
		var r: float = e["r"]
		if e["spawn"] > 0.0:
			var k: float = e["spawn"] / 0.7
			draw_arc(pos, r + 40.0 * k, 0.0, TAU, 32, Color(c.r, c.g, c.b, 0.7 * (1.0 - k) + 0.1), 2.0, true)
			neon_poly(pos, e["ang"], maxf(r * (1.0 - k), 1.0), e["sides"], c, 1.5, 0.0)
			continue
		if e["flash"] > 0.0:
			c = Color(1, 1, 1)
		var ang: float = e["ang"]
		if e["kind"] == "splitter":
			ang += PI / 4.0
		neon_poly(pos, ang, r, e["sides"], c, 2.5, 0.15)
		if e["kind"] == "boss":
			neon_poly(pos, -ang * 1.5, r * 0.6, 5, c, 2.0, 0.1)
		elif e["kind"] == "tank":
			neon_poly(pos, -ang, r * 0.5, 6, c, 1.5, 0.1)

	# enemy bullets
	for b in ebullets:
		draw_circle(b["pos"], 11.0, Color(1, 0.3, 0.6, 0.15))
		draw_circle(b["pos"], 5.0, Color(1, 0.4, 0.7))

	# player bullets
	for b in bullets:
		var tail: Vector2 = b["pos"] - b["vel"].normalized() * 14.0
		draw_line(tail, b["pos"], Color(0.3, 1, 1, 0.25), 8.0)
		draw_line(tail, b["pos"], Color(0.8, 1, 1), 3.0)

	# particles
	for p in parts:
		var c: Color = p["col"]
		var k: float = p["life"] / p["max"]
		draw_circle(p["pos"], p["size"] * (0.4 + k), Color(c.r, c.g, c.b, k))

	# player
	if state == PLAY or (state == PAUSE):
		var visible := pinv <= 0.0 or int(time * 20.0) % 2 == 0
		if visible:
			var d := Vector2.from_angle(pangle)
			var pts := PackedVector2Array([ppos + d * 20.0, ppos + d.rotated(2.5) * 15.0, ppos - d * 5.0, ppos + d.rotated(-2.5) * 15.0])
			neon_pts(pts, character_colors[selected_character], 2.5, 0.2)
			var flame := 6.0 + randf() * 6.0
			draw_line(ppos - d * 5.0, ppos - d * (5.0 + flame), Color(1, 0.6, 0.2, 0.9), 3.0)
		if p_shield > 0.0:
			neon_circle(ppos, 28.0, Color(0.4, 0.6, 1), 2.0)

	# floating text
	for tx in texts:
		var c: Color = tx["col"]
		text_c(tx["pos"], tx["s"], 18, Color(c.r, c.g, c.b, clampf(tx["life"] * 2.0, 0.0, 1.0)))


func draw_ui() -> void:
	if state == MENU:
		draw_menu()
		return
	if state == SELECT:
		draw_select()
		return
	if state == SHOP:
		draw_shop()
		return

	text_l(Vector2(24, 40), "SCORE  %d" % score, 28, Color(1, 1, 1))
	text_l(Vector2(24, 66), "BEST  %d" % maxi(high, score), 16, Color(0.6, 0.7, 1.0))
	if combo > 0:
		var mult := 1 + mini(combo / 5, 9)
		text_l(Vector2(24, 96), "x%d   COMBO %d" % [mult, combo], 22, Color(1, 0.85, 0.2))
		draw_rect(Rect2(24, 104, 160.0 * combo_timer / 3.0, 4), Color(1, 0.85, 0.2, 0.8))

	text_c(Vector2(W / 2.0, 34), "STAGE %d   /   WAVE %d" % [stage, wave], 26, Color(0.7, 0.9, 1.0), true)

	for i in php:
		neon_poly(Vector2(W - 36.0 - i * 32.0, 34), -PI / 2.0, 11.0, 3, Color(0.3, 1, 1), 2.0, 0.3)

	# boss bar
	for e in enemies:
		if e["kind"] == "boss" and not e.get("dead", false):
			var f: float = float(e["hp"]) / float(e["maxhp"])
			draw_rect(Rect2(W / 2.0 - 250.0, 62, 500, 10), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(W / 2.0 - 250.0, 62, 500.0 * maxf(f, 0.0), 10), Color(1, 0.2, 0.6))

	# dash + powerups
	var by := H - 30.0
	var dash_ready: float = 1.0 - pdash_cd / DASH_CD
	draw_rect(Rect2(24, by, 150, 8), Color(1, 1, 1, 0.12))
	var dcol := Color(0.3, 0.6, 0.8)
	if dash_ready >= 1.0:
		dcol = Color(0.3, 1, 1)
	draw_rect(Rect2(24, by, 150.0 * dash_ready, 8), dcol)
	text_l(Vector2(24, by - 8), "DASH", 14, Color(0.7, 0.9, 1))
	var py := by - 36.0
	if p_triple > 0.0:
		text_l(Vector2(24, py), "TRIPLE  %.0fs" % p_triple, 16, Color(0.3, 1, 1))
		py -= 22.0
	if p_rapid > 0.0:
		text_l(Vector2(24, py), "RAPID  %.0fs" % p_rapid, 16, Color(1, 0.9, 0.2))
		py -= 22.0
	if p_shield > 0.0:
		text_l(Vector2(24, py), "SHIELD  %.0fs" % p_shield, 16, Color(0.4, 0.6, 1))

	if state == PLAY and DisplayServer.is_touchscreen_available():
		draw_arc(Vector2(130, H - 145), 62, 0.0, TAU, 40, Color(0.3, 1, 1, 0.35), 3.0)
		draw_circle(touch_move if touch_move_id >= 0 else Vector2(130, H - 145), 18, Color(0.3, 1, 1, 0.25))
		draw_arc(Vector2(W - 105, H - 105), 48, 0.0, TAU, 40, Color(1, 0.4, 0.8, 0.4), 3.0)
		text_c(Vector2(W - 105, H - 105), "DASH", 16, Color(1, 0.7, 0.9))
	if banner > 0.0:
		var a := clampf(banner / 0.6, 0.0, 1.0)
		text_c(Vector2(W / 2.0, H / 2.0 - 140.0), banner_text, 64, Color(1, 1, 1, a), true)

	if flash > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(flash_col.r, flash_col.g, flash_col.b, flash * 0.35))

	if state == PLAY:
		var m := get_global_mouse_position()
		draw_arc(m, 10.0, 0.0, TAU, 20, Color(1, 1, 1, 0.9), 1.5, true)
		draw_circle(m, 1.5, Color(1, 1, 1))
	elif state == PAUSE:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.55))
		text_c(Vector2(W / 2.0, H / 2.0 - 30.0), "PAUSED", 72, Color(1, 1, 1), true)
		text_c(Vector2(W / 2.0, H / 2.0 + 40.0), "Click or press P to resume   -   R to restart", 20, Color(0.7, 0.9, 1.0))
	elif state == OVER:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.6))
		text_c(Vector2(W / 2.0, H / 2.0 - 130.0), "GAME OVER", 84, Color(1, 0.3, 0.4), true)
		text_c(Vector2(W / 2.0, H / 2.0 - 40.0), "SCORE  %d" % score, 44, Color(1, 1, 1))
		text_c(Vector2(W / 2.0, H / 2.0 + 10.0), "Reached wave %d     Best %d" % [wave, high], 22, Color(0.7, 0.9, 1.0))
		if new_high and int(time * 3.0) % 2 == 0:
			text_c(Vector2(W / 2.0, H / 2.0 + 55.0), "NEW RECORD!", 30, Color(1, 0.85, 0.2), true)
		if time - over_at > 0.6:
			text_c(Vector2(W / 2.0, H / 2.0 + 115.0), "Click or press R to play again", 22, Color(0.3, 1, 1))


func draw_menu() -> void:
	var bob := sin(time * 2.0) * 6.0
	text_c(Vector2(W / 2.0, 155.0 + bob), "NEON SURGE", 104, Color(0.3, 1, 1), true)
	text_c(Vector2(W / 2.0, 230.0), "SURVIVE THE WAVES  -  BEAT THE BOSSES", 22, Color(1, 0.4, 0.8))
	text_c(Vector2(W / 2.0, 300.0), "BEST  %d     CREDITS  %d" % [high, coins], 24, Color(1, 0.85, 0.2))
	draw_menu_button(Rect2(420, 360, 440, 66), "START GAME")
	draw_menu_button(Rect2(420, 445, 440, 66), "CHARACTER SELECT")
	draw_menu_button(Rect2(420, 530, 440, 66), "UPGRADE SHOP")
	text_c(Vector2(W / 2.0, 635.0), "WASD MOVE  |  MOUSE AIM + SHOOT  |  SPACE DASH  |  P PAUSE", 17, Color(0.65, 0.78, 1.0))


func draw_menu_button(rect: Rect2, label: String) -> void:
	draw_rect(rect, Color(0.05, 0.18, 0.28, 0.8), true)
	draw_rect(rect, Color(0.3, 1, 1, 0.8), false, 2.0)
	text_c(Vector2(rect.position.x + rect.size.x / 2.0, rect.position.y + rect.size.y / 2.0), label, 25, Color(1, 1, 1), true)


func draw_select() -> void:
	text_c(Vector2(W / 2.0, 110), "CHOOSE YOUR RUNNER", 54, Color(0.3, 1, 1), true)
	text_l(Vector2(35, 55), "CLICK TOP LEFT TO BACK", 16, Color(0.7, 0.8, 1))
	for i in 4:
		var x := 160.0 + i * 240.0
		var col: Color = character_colors[i]
		draw_rect(Rect2(x - 85, 250, 170, 230), Color(0.04, 0.1, 0.18, 0.9), true)
		draw_rect(Rect2(x - 85, 250, 170, 230), col if i == selected_character else Color(0.3, 0.4, 0.6), false, 3.0)
		neon_poly(Vector2(x, 335), -PI / 2, 38, 3, col, 4.0, 0.2)
		text_c(Vector2(x, 415), character_names[i], 24, col)
		if i == selected_character:
			text_c(Vector2(x, 455), "SELECTED", 16, Color(1, 0.85, 0.2))
	draw_menu_button(Rect2(420, 560, 440, 65), "PLAY")


func draw_shop() -> void:
	text_c(Vector2(W / 2.0, 115), "UPGRADE SHOP", 58, Color(0.3, 1, 1), true)
	text_c(Vector2(W / 2.0, 175), "CREDITS: %d" % coins, 27, Color(1, 0.85, 0.2))
	text_l(Vector2(35, 55), "CLICK TOP LEFT TO BACK", 16, Color(0.7, 0.8, 1))
	var labels := [
		"DAMAGE  -  Level %d/5  -  Cost %d" % [upgrade_damage, 100 + upgrade_damage * 100],
		"MAX HEALTH  -  Level %d/5  -  Cost %d" % [upgrade_health, 100 + upgrade_health * 100],
		"MOVE SPEED  -  Level %d/5  -  Cost %d" % [upgrade_speed, 100 + upgrade_speed * 100],
	]
	for i in 3:
		var y := 235.0 + i * 110.0
		draw_menu_button(Rect2(300, y, 680, 78), labels[i])
	text_c(Vector2(W / 2.0, 600), "Earn credits by defeating enemies. Upgrades are saved automatically.", 18, Color(0.7, 0.85, 1))
