class_name FightHud
extends CanvasLayer
## What the player sees of a fight: a thin line of health and a thinner one of stamina at the bottom of the picture,
## a small line over the opponent's head after he has been hit, a red flush when the player is hurt, and short
## messages. No frames or icons: the body and the camera say the rest. With a gun in the hand there are three more
## things: a crosshair that opens as the aim gets worse, the rounds left, and a thin line for the armour worn.

const BAR_WIDTH := 360.0

var player: Fighter
var enemy: Fighter
var rig: CameraRig

var _bars := _Bars.new()
var _pain := ColorRect.new()
var _title := Label.new()
var _sub := Label.new()
var _flush := 0.0
var _enemy_seen := 0.0
var _gun_hooked := false
var _hit_mark := 0.0  ## seconds left of the little cross that says a round found someone
var _hit_kind := "flesh"
var _title_tween: Tween


func _ready() -> void:
	_pain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/pain.gdshader")
	_pain.material = material
	add_child(_pain)
	_bars.hud = self
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bars)
	for label: Label in [_title, _sub]:
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		label.add_theme_constant_override("outline_size", 8)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	_title.add_theme_font_size_override("font_size", 64)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.position.y = 150.0
	_title.modulate.a = 0.0
	_sub.add_theme_font_size_override("font_size", 26)
	_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sub.position.y = 240.0
	_sub.modulate.a = 0.0
	player.struck.connect(_on_struck)
	enemy.struck.connect(_on_struck)
	player.blocked.connect(_on_blocked)


func _on_struck(victim: Fighter, _attacker: Fighter, hit: Dictionary) -> void:
	if victim == player:
		_flush = maxf(_flush, clampf(float(hit.damage_done) / 14.0, 0.25, 1.0))
	else:
		_enemy_seen = 3.5


func _on_shot(shot: Dictionary) -> void:
	if shot.hit.is_empty():
		return
	_hit_mark = 0.22
	_hit_kind = "kill" if not shot.result.fighter.is_alive() else str(shot.surface)
	_enemy_seen = 3.5


func _on_blocked(victim: Fighter, _attacker: Fighter, _hit: Dictionary) -> void:
	if victim == enemy:
		_enemy_seen = 3.5


## A big word and a smaller line under it, which fade in and hold.
func say(title: String, sub := "") -> void:
	_title.text = title
	_sub.text = sub
	for label: Label in [_title, _sub]:
		label.size = Vector2.ZERO
		label.position.x = -label.get_minimum_size().x * 0.5 + get_viewport().get_visible_rect().size.x * 0.5
	if _title_tween:
		_title_tween.kill()
	_title_tween = create_tween().set_parallel(true)
	_title_tween.tween_property(_title, "modulate:a", 1.0, 0.6)
	_title_tween.tween_property(_sub, "modulate:a", 1.0, 0.6).set_delay(0.5)


func clear() -> void:
	if _title_tween:
		_title_tween.kill()
	_title.modulate.a = 0.0
	_sub.modulate.a = 0.0


func _process(delta: float) -> void:
	if not _gun_hooked and player.gun != null:
		_gun_hooked = true
		player.gun.fired.connect(_on_shot)
	_hit_mark = maxf(0.0, _hit_mark - delta)
	_flush = maxf(0.0, _flush - delta * 1.1)
	_enemy_seen = maxf(0.0, _enemy_seen - delta)
	var m := _pain.material as ShaderMaterial
	m.set_shader_parameter("pain", _flush * _flush)
	var low := 1.0 - clampf(player.health / (player.max_health * 0.4), 0.0, 1.0)
	m.set_shader_parameter("weak", low if player.is_alive() else 1.0)
	_bars.queue_redraw()


class _Bars:
	extends Control

	var hud: FightHud
	var _health := 1.0
	var _ghost := 1.0
	var _stamina := 1.0
	var _enemy_health := 1.0
	var _enemy_ghost := 1.0

	func _draw() -> void:
		var player := hud.player
		var delta := get_process_delta_time()
		var now := clampf(player.health / player.max_health, 0.0, 1.0)
		_health = move_toward(_health, now, delta * 2.0)
		_ghost = move_toward(_ghost, now, delta * 0.35) if _ghost > now else now
		_stamina = lerpf(_stamina, clampf(player.stamina / player.max_stamina, 0.0, 1.0), 1.0 - exp(-12.0 * delta))
		var centre := size.x * 0.5
		var y := size.y - 58.0
		var w := BAR_WIDTH
		draw_rect(Rect2(centre - w * 0.5, y, w, 5.0), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(centre - w * 0.5, y, w * _ghost, 5.0), Color(0.55, 0.08, 0.06, 0.9))
		var tone := Color(0.93, 0.92, 0.88).lerp(Color(0.9, 0.18, 0.12), clampf((0.4 - now) / 0.4, 0.0, 1.0))
		draw_rect(Rect2(centre - w * 0.5, y, w * _health, 5.0), tone)
		var sw := w * 0.8
		var tired := player.exhausted > 0.0
		var s_tone := Color(0.86, 0.3, 0.2, 0.9) if tired else Color(0.72, 0.8, 0.86, 0.75)
		draw_rect(Rect2(centre - sw * 0.5, y + 11.0, sw, 3.0), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(centre - sw * 0.5, y + 11.0, sw * _stamina, 3.0), s_tone)
		# a small line over the opponent's head, only for a few seconds after he has been hit
		var foe := hud.enemy
		if hud._enemy_seen > 0.0 and is_instance_valid(foe) and hud.rig and not hud.rig.camera.is_position_behind(foe.global_position):
			var spot := hud.rig.camera.unproject_position(foe.global_position + Vector3(0.0, 2.08, 0.0))
			var e_now := clampf(foe.health / foe.max_health, 0.0, 1.0)
			_enemy_health = move_toward(_enemy_health, e_now, delta * 2.0)
			_enemy_ghost = move_toward(_enemy_ghost, e_now, delta * 0.35) if _enemy_ghost > e_now else e_now
			var a := clampf(hud._enemy_seen, 0.0, 1.0)
			var ew := 74.0
			draw_rect(Rect2(spot.x - ew * 0.5, spot.y, ew, 3.0), Color(0, 0, 0, 0.4 * a))
			draw_rect(Rect2(spot.x - ew * 0.5, spot.y, ew * _enemy_ghost, 3.0), Color(0.55, 0.08, 0.06, 0.9 * a))
			draw_rect(Rect2(spot.x - ew * 0.5, spot.y, ew * _enemy_health, 3.0), Color(0.93, 0.92, 0.88, a))
		_draw_armour(centre, y)
		if player.gun != null and player.gun.in_hand():
			_draw_gun(player.gun)

	## Thin steel lines above the health line, one for each piece of armour worn, as long as what is left of it.
	func _draw_armour(centre: float, y: float) -> void:
		var row := 0
		for item: String in ["helmet", "plates", "vest"]:
			if not hud.player.gear.has(item):
				continue
			var left := hud.player.gear.fraction(item)
			var w := BAR_WIDTH * (0.28 if item == "helmet" else 0.62)
			var at := y - 8.0 - 6.0 * row
			var tone := Color(0.55, 0.68, 0.78, 0.85).lerp(Color(0.85, 0.35, 0.2, 0.9), clampf(1.0 - left * 2.0, 0.0, 1.0))
			draw_rect(Rect2(centre - w * 0.5, at, w, 2.0), Color(0, 0, 0, 0.35))
			draw_rect(Rect2(centre - w * 0.5, at, w * left, 2.0), tone)
			row += 1

	## The crosshair (four short ticks that open with the spread, a dot when aiming), a cross when a round finds a body,
	## the reload line, and the rounds left.
	func _draw_gun(gun: Firearm) -> void:
		var middle := size * 0.5
		var ready := gun.state == Firearm.State.READY or gun.state == Firearm.State.RELOADING
		if ready and hud.rig != null:
			var fov := hud.rig.camera.fov
			var open := tan(deg_to_rad(gun.spread_now())) * (size.y * 0.5) / tan(deg_to_rad(fov * 0.5))
			var gap := 5.0 + clampf(open, 0.0, 140.0)
			var seen := Ballistics.trace(hud.rig.get_world_3d().direct_space_state, hud.rig.camera.global_position,
					hud.rig.view_direction(), 120.0, [hud.player])
			var on_man: bool = seen.kind == "body" and seen.fighter.is_alive()
			var tone := Color(0.95, 0.35, 0.28) if on_man else Color(0.95, 0.94, 0.9)
			tone.a = 0.5 + 0.4 * gun.aim_amount
			for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var from := middle + way * gap
				draw_line(from + Vector2.ONE * 1.0, from + way * 9.0 + Vector2.ONE * 1.0, Color(0, 0, 0, 0.5 * tone.a), 3.0)
				draw_line(from, from + way * 9.0, tone, 1.6)
			if gun.aim_amount > 0.5:
				draw_circle(middle, 1.6, tone)
			if gun.state == Firearm.State.RELOADING:
				var w := 46.0
				draw_rect(Rect2(middle.x - w * 0.5, middle.y + gap + 22.0, w, 2.0), Color(0, 0, 0, 0.4))
				draw_rect(Rect2(middle.x - w * 0.5, middle.y + gap + 22.0, w * gun.reload_progress(), 2.0), Color(0.95, 0.94, 0.9, 0.85))
		if hud._hit_mark > 0.0:
			var a := clampf(hud._hit_mark / 0.22, 0.0, 1.0)
			var mark: Color = {"kill": Color(0.95, 0.25, 0.2), "armour": Color(0.6, 0.72, 0.85), "concrete": Color.WHITE}.get(hud._hit_kind, Color(1, 1, 1))
			mark.a = a
			for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(middle + corner * 7.0, middle + corner * 14.0, mark, 2.0)
		# the rounds left, small, in the corner
		var font := ThemeDB.fallback_font
		var count := str(gun.magazine)
		var corner := Vector2(size.x - 54.0, size.y - 50.0)
		var low := gun.magazine <= 3
		var colour := Color(0.95, 0.4, 0.3) if low else Color(0.95, 0.94, 0.9, 0.92)
		# the count ends at the corner point (a right-aligned string fills the 80 wide box that starts at the point it is given)
		draw_string_outline(font, corner - Vector2(80.0, 0.0), count, HORIZONTAL_ALIGNMENT_RIGHT, 80.0, 34, 6, Color(0, 0, 0, 0.8))
		draw_string(font, corner - Vector2(80.0, 0.0), count, HORIZONTAL_ALIGNMENT_RIGHT, 80.0, 34, colour)
		var spare := " / %d" % gun.reserve
		draw_string_outline(font, corner + Vector2(2.0, 0.0), spare, HORIZONTAL_ALIGNMENT_LEFT, 80.0, 20, 5, Color(0, 0, 0, 0.8))
		draw_string(font, corner + Vector2(2.0, 0.0), spare, HORIZONTAL_ALIGNMENT_LEFT, 80.0, 20, Color(0.8, 0.8, 0.78, 0.8))
		if gun.magazine == 0 and gun.state == Firearm.State.READY and gun.reserve > 0:
			var hint := "R  reload"
			draw_string_outline(font, middle + Vector2(-60.0, 64.0), hint, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20, 5, Color(0, 0, 0, 0.8))
			draw_string(font, middle + Vector2(-60.0, 64.0), hint, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20, Color(0.95, 0.4, 0.3))
