class_name Sfx
extends Node
## Small voice pool for the synthesized effects, plus the music loop.

const VOICES := 12
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _streams := {}
var _music := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	add_child(_music)
	var song: AudioStreamWAV = load("res://assets/sfx/music.wav")
	song.loop_mode = AudioStreamWAV.LOOP_FORWARD
	song.loop_end = int(song.get_length() * song.mix_rate)
	_music.stream = song
	_music.volume_db = -13.0
	_music.play()


func play(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(sound):
		_streams[sound] = load("res://assets/sfx/%s.wav" % sound)
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.volume_db = volume_db - 3.0
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
