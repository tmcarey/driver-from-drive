class_name Music
extends Node
## Plays every track in res://music in a shuffled loop with slow crossfades. Tracks are loaded from
## raw bytes so new files dropped into the folder work without an editor import.

signal track_started(title: String)

const FADE := 4.0

var tracks: Array = []      # [title, stream]
var players: Array = []
var cur := 0
var idx := -1
var _fading := 0.0
var volume_db := -4.0


func setup() -> void:
	for i in range(2):
		var p = AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		players.append(p)
	var d = DirAccess.open("res://music")
	if d == null:
		return
	var names = []
	for f in d.get_files():
		if f.ends_with(".mp3") or f.ends_with(".ogg"):
			names.append(f)
	names.sort()
	for f in names:
		var path = "res://music/" + f
		var stream
		if f.ends_with(".mp3"):
			stream = AudioStreamMP3.new()
			stream.data = FileAccess.get_file_as_bytes(path)
		else:
			stream = AudioStreamOggVorbis.load_from_file(path)
		if stream != null:
			tracks.append([f.get_basename().replace("_", " "), stream])
	if not tracks.is_empty():
		idx = randi() % tracks.size() - 1
		next()


func next() -> void:
	if tracks.is_empty():
		return
	idx = (idx + 1) % tracks.size()
	var other = 1 - cur
	players[other].stream = tracks[idx][1]
	players[other].volume_db = -40.0
	players[other].play()
	cur = other
	_fading = FADE
	track_started.emit(tracks[idx][0])


func _process(dt: float) -> void:
	if tracks.is_empty():
		return
	var p: AudioStreamPlayer = players[cur]
	var o: AudioStreamPlayer = players[1 - cur]
	if _fading > 0.0:
		_fading -= dt
		var t = clamp(1.0 - _fading / FADE, 0.0, 1.0)
		p.volume_db = lerp(-40.0, volume_db, sqrt(t))
		o.volume_db = lerp(volume_db, -60.0, t)
		if t >= 1.0:
			o.stop()
	else:
		p.volume_db = volume_db
	if p.playing and p.stream != null:
		var left = p.stream.get_length() - p.get_playback_position()
		if left < FADE and _fading <= 0.0:
			next()
	elif not p.playing and _fading <= 0.0:
		next()
