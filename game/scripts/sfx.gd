class_name Sfx
extends Node
## Plays recorded sound at a place in the world. Sounds are ordinary files in res://assets/audio/<event>/ and an event
## plays one of them at random, never the same twice in a row, with a little pitch variation, so a long fight does
## not sound like a loop. An event with no files is silent: a build without the sound library still runs.

static var instance: Sfx
## The last events asked for, oldest first, whether or not a recording exists (so tests can hear what was meant).
static var history: Array[String] = []

const ROOT := "res://assets/audio/"
const VOICES := 16

## How loud each event is, in decibels (the files themselves are all levelled to the same peak).
const LEVEL := {
	"swing": -9.0,
	"hit_light": -3.0,
	"hit_heavy": 0.0,
	"hit_face": -1.0,
	"hit_body": -3.0,
	"hit_kick": 0.0,
	"block": 1.0,
	"fall": -2.0,
	"step_concrete": -9.0,
	"step_puddle": -7.0,
	"far_horn": -3.0,
	"far_dog": -5.0,
	"grunt_hit": -4.0,
	"cloth": -13.0,
	"breath_player": -5.0,
	"breath_enemy": -5.0,
	"shot_pistol": -1.0,
	"gun_draw": -10.0,
	"gun_holster": -10.0,
	"gun_dry": -8.0,
	"gun_mag_out": -8.0,
	"gun_mag_in": -8.0,
	"gun_slide": -7.0,
	"gun_casing": -14.0,
	"impact_concrete": -4.0,
	"impact_metal": -3.0,
	"impact_flesh": -5.0,
	"impact_armour": -4.0,
	"bullet_whiz": -3.0,
	"torch_click": -9.0,
}

var _banks := {}
var _last := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0


func _ready() -> void:
	instance = self
	protect_output()
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 12.0  # close combat is heard at full strength
		voice.max_distance = 80.0
		voice.attenuation_filter_cutoff_hz = 20500.0
		add_child(voice)
		_voices.append(voice)


## A blow, a grunt, a rustle, footsteps and the night can add up past the loudest level a recording can hold, which is
## heard as a crackle (the fight video reached 0 dB). A limiter on the main output keeps the sum under it, once.
static func protect_output() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			return
	var limiter := AudioEffectLimiter.new()
	limiter.threshold_db = -6.0
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)


static func limited() -> bool:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			return true
	return false


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Plays one sound of `event` at `at`. `volume_db` adds to the event's own level.
static func play(event: String, at: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if instance != null:
		history.append(event)
		if history.size() > 64:
			history.pop_front()
		instance._play(event, at, volume_db, pitch)


## The sounds of an event (for the area's beds, which loop instead of playing once).
static func sounds(event: String) -> Array[AudioStream]:
	return instance._bank(event) if instance != null else Array([], TYPE_OBJECT, &"AudioStream", null)


## True if the event has at least one sound (for tests).
static func has(event: String) -> bool:
	return instance != null and not instance._bank(event).is_empty()


func _play(event: String, at: Vector3, volume_db: float, pitch: float) -> void:
	var bank := _bank(event)
	if bank.is_empty():
		return
	var pick := randi() % bank.size()
	if bank.size() > 1 and pick == _last.get(event, -1):
		pick = (pick + 1 + randi() % (bank.size() - 1)) % bank.size()
	_last[event] = pick
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = bank[pick]
	voice.global_position = at
	voice.volume_db = float(LEVEL.get(event, 0.0)) + volume_db
	voice.pitch_scale = pitch * randf_range(0.95, 1.05)
	voice.play()


func _bank(event: String) -> Array[AudioStream]:
	if _banks.has(event):
		return _banks[event]
	var found: Array[AudioStream] = []
	var seen := {}
	var folder := DirAccess.open(ROOT + event)  # no folder means no sounds for this event (a build without sounds)
	for file: String in (folder.get_files() if folder != null else PackedStringArray()):
		# an exported game lists "name.ogg.import" or "name.ogg.remap", the sound itself is loaded as "name.ogg"
		var sound_file: String = file.trim_suffix(".import").trim_suffix(".remap")
		if seen.has(sound_file) or sound_file.get_extension() not in ["ogg", "wav", "mp3"]:
			continue
		seen[sound_file] = true
		var stream := load(ROOT + event + "/" + sound_file) as AudioStream
		if stream != null:
			found.append(stream)
	_banks[event] = found
	return found
