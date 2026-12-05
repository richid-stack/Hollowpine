class_name AreaAudio
extends Node
## The sound of the night yard: slow beds that loop for as long as you are there (the harbour, insects and frogs, the
## hum of the town), and now and then something far away, a ship's horn over the water or a dog in the streets.
## Like all the sound, the recordings come from the private build; without them the yard is silent but runs.

## Each bed is a folder under res://assets/audio/ holding one loop, with how loud it plays in decibels.
const BEDS := {"bed_harbour": -3.0, "bed_night": -5.0, "bed_town": -11.0}

var player: Node3D
var _clock := 0.0
var _next_horn := 22.0
var _next_dog := 12.0
var beds_playing := 0  ## how many beds found a recording (for tests)


func _ready() -> void:
	for bed: String in BEDS:
		var found := Sfx.sounds(bed)
		if found.is_empty():
			continue
		var stream: AudioStream = found[0]
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		var voice := AudioStreamPlayer.new()
		voice.stream = stream
		voice.volume_db = BEDS[bed]
		add_child(voice)
		voice.play(randf() * maxf(stream.get_length() - 1.0, 0.0))  # start somewhere in it, as if it had always been on
		beds_playing += 1


func _process(delta: float) -> void:
	if player == null:
		return
	_clock += delta
	if _clock >= _next_horn:
		# over the water, to the north-west, a long way off
		_next_horn = _clock + randf_range(40.0, 85.0)
		Sfx.play("far_horn", player.global_position + Vector3(-0.6, 0.0, -0.8) * 55.0 + Vector3(randf_range(-12.0, 12.0), 4.0, 0.0))
	if _clock >= _next_dog:
		# in the town streets beyond the wall, to the south-east
		_next_dog = _clock + randf_range(14.0, 48.0)
		var bearing := randf_range(-0.9, 0.9)
		Sfx.play("far_dog", player.global_position + Vector3(sin(bearing + 2.2), 0.0, -cos(bearing + 2.2)) * 42.0)
