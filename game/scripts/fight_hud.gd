class_name FightHud
extends CanvasLayer
## What the player sees of a fight: a thin line of health and a thinner one of stamina at the bottom of the picture,
## a small line over the opponent's head after he has been hit, a red flush when the player is hurt, and short
## messages. No frames, icons or numbers: the body and the camera say the rest.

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
