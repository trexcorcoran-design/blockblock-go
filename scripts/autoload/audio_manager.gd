extends Node

## Autoload: chiptune sound effects generated at runtime, plus the original
## background music loops in assets/music/ (rendered by tools/make_music.py).
##
## Every place that plays music has three on-theme tracks, each with its own
## tempo, groove and instrument palette (none of them are remixes of each other
## except Afterglow Overdrive, the documented Champions remix of the menu theme):
##   menu       -> calm / lounge: synthwave lounge, swung electro-funk, 6/8 cruise
##   champions  -> pumped-up arcade: menu remix, synth-brass anthem, chiptune-funk
##   classic    -> pure 8-bit (pulse/triangle/noise only): platformer, 3/4 waltz, sprint
##   impossible -> fast distorted darksynth: four-on-the-floor, acid electro, breakbeat
##
## Settings -> Audio picks a track per place and can preview any of them. The
## choices are stored in the save file as settings.music_tracks.

const RATE := 22050

const MUSIC_CONTEXTS := ["menu", "champions", "classic", "impossible"]

const CONTEXT_LABELS := {
	"menu": "Home menu",
	"champions": "Champions",
	"classic": "Classic",
	"impossible": "Impossible",
}

const MUSIC_FILES := {
	"menu": [
		"res://assets/music/menu_theme.ogg",
		"res://assets/music/menu_theme_2.ogg",
		"res://assets/music/menu_theme_3.ogg",
	],
	"champions": [
		"res://assets/music/champions_theme.ogg",
		"res://assets/music/champions_theme_2.ogg",
		"res://assets/music/champions_theme_3.ogg",
	],
	"classic": [
		"res://assets/music/classic_theme.ogg",
		"res://assets/music/classic_theme_2.ogg",
		"res://assets/music/classic_theme_3.ogg",
	],
	"impossible": [
		"res://assets/music/impossible_theme.ogg",
		"res://assets/music/impossible_theme_2.ogg",
		"res://assets/music/impossible_theme_3.ogg",
	],
}

## Display names and short descriptions, in the same order as MUSIC_FILES.
const TRACK_INFO := {
	"menu": [
		["Afterglow Arcade", "88 BPM synthwave lounge"],
		["Neon Dusk", "104 BPM electro-funk"],
		["Midnight Drive", "108 BPM 6/8 night cruise"],
	],
	"champions": [
		["Afterglow Overdrive", "132 BPM menu-theme remix"],
		["Turbo Stack", "140 BPM arcade anthem"],
		["Hyper Current", "144 BPM chiptune-funk"],
	],
	"classic": [
		["Pixel Circuit", "150 BPM 8-bit platformer"],
		["Cartridge Quest", "126 BPM 8-bit waltz"],
		["Bit Runner", "172 BPM 8-bit sprint"],
	],
	"impossible": [
		["Overdrive", "168 BPM darksynth"],
		["Meltdown", "176 BPM acid darksynth"],
		["Terminal Velocity", "186 BPM breakbeat darksynth"],
	],
}

## How long a preview plays before the normal screen track comes back.
const PREVIEW_SECONDS := 12.0

## Bare-bones browser mode: one fixed, on-theme track per place (taken from the
## four-track selection) instead of the full library and picker. Indexes match
## MUSIC_FILES / TRACK_INFO:
##   Home       -> Midnight Drive  (menu_theme_3.ogg)
##   Champions  -> Turbo Stack     (champions_theme_2.ogg)
##   Classic    -> Bit Runner      (classic_theme_3.ogg)
##   Impossible -> Meltdown        (impossible_theme_2.ogg)
const LITE_TRACKS := {"menu": 2, "champions": 1, "classic": 2, "impossible": 1}

## Name of the "follow Windows / system default" output device choice.
const DEFAULT_OUTPUT_DEVICE := "Default"

signal preview_changed

var music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index := 0
var _sfx_db := 0.0
var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _context := "menu"
var _preview_context := ""
var _preview_index := -1
var _preview_left := 0.0
## True in the browser build (and while a test forces lite mode).
var _lite := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lite = OS.has_feature("web")
	_build_streams()
	_load_music()

	music_player = AudioStreamPlayer.new()
	add_child(music_player)

	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

	_context = "menu"
	apply_output_device()
	_apply_track(true)
	apply_volumes()


## True when the bare-bones browser music rules are active: no music picker,
## no previews, one fixed track per place, and only those four streams loaded.
func is_lite() -> bool:
	return _lite


## Switches between the full track library and the bare-bones browser rules.
## The web build turns this on at startup; tests use it to cover both modes.
func set_lite_mode(enabled: bool) -> void:
	if _lite == enabled:
		return
	if _preview_context != "":
		stop_preview()
	_lite = enabled
	_music_streams.clear()
	_load_music()
	_apply_track(true)


func _process(delta: float) -> void:
	if _preview_context == "":
		return
	_preview_left -= delta
	if _preview_left <= 0.0:
		stop_preview()


func _load_music() -> void:
	for context in MUSIC_FILES.keys():
		var loaded: Array = []
		var paths: Array = MUSIC_FILES[context]
		if _lite:
			# Browser build: load only the single fixed track for each place.
			paths = [paths[int(LITE_TRACKS.get(context, 0))]]
		for path in paths:
			if not ResourceLoader.exists(path):
				continue
			var stream: AudioStream = load(path)
			if stream == null:
				continue
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			elif stream is AudioStreamWAV:
				var wav := stream as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = int(wav.get_length() * wav.mix_rate)
			loaded.append(stream)
		if not loaded.is_empty():
			_music_streams[context] = loaded


static func context_label(context: String) -> String:
	return str(CONTEXT_LABELS.get(context, context))


static func track_count(context: String) -> int:
	return (MUSIC_FILES.get(context, []) as Array).size()


## e.g. "Neon Dusk · 104 BPM electro-funk" for the settings dropdown.
static func track_display(context: String, index: int) -> String:
	var info: Array = TRACK_INFO.get(context, [])
	if index < 0 or index >= info.size():
		return "Track %d" % (index + 1)
	return "%s — %s" % [info[index][0], info[index][1]]


## The saved track index for one place, clamped to a valid option. In browser
## lite mode the saved choice is ignored in favour of the fixed track.
func selected_index(context: String) -> int:
	if _lite:
		return clampi(int(LITE_TRACKS.get(context, 0)), 0, maxi(0, track_count(context) - 1))
	var saved: Variant = SaveManager.setting("music_tracks", {})
	var pick: Variant = 0
	if typeof(saved) == TYPE_DICTIONARY:
		pick = (saved as Dictionary).get(context, 0)
	var index := 0
	if typeof(pick) == TYPE_INT or typeof(pick) == TYPE_FLOAT:
		index = int(pick)
	return clampi(index, 0, maxi(0, track_count(context) - 1))


## All four choices as a fresh dictionary, safe to hand to SaveManager.
func track_choices() -> Dictionary:
	if _lite:
		return LITE_TRACKS.duplicate()
	var out := {}
	for context in MUSIC_CONTEXTS:
		out[context] = selected_index(context)
	return out


func _stream_for(context: String, index: int) -> AudioStream:
	if _lite:
		index = int(LITE_TRACKS.get(context, 0))
	var list: Array = _music_streams.get(context, [])
	if list.is_empty():
		list = _music_streams.get("menu", [])
	if list.is_empty():
		return null
	if _lite and list.size() == 1:
		return list[0]
	return list[clampi(index, 0, list.size() - 1)]


## Switches which place the music follows ("menu", "champions", "classic" or
## "impossible"). Any running preview is cancelled first.
func set_music_context(context: String) -> void:
	if _preview_context != "":
		stop_preview()
	_context = context if context in MUSIC_CONTEXTS else "menu"
	_apply_track(false)


## Context whose selected track is meant to play right now.
func current_track_key() -> String:
	return _context if _context in MUSIC_CONTEXTS else "menu"


## Index of the track currently loaded in the music player (preview aware).
func current_track_index() -> int:
	if _preview_context != "":
		return _preview_index
	return selected_index(current_track_key())


## Called by SaveManager when settings.music_tracks changes.
func on_track_choice_changed() -> void:
	if _lite:
		return
	if _preview_context == "":
		_apply_track(false)


## Saves a track choice for one place and immediately previews it, so picking
## an option lets the player hear exactly what they chose. Browser lite mode
## has no picker, so choices are ignored there.
func select_track(context: String, index: int) -> void:
	if _lite or not context in MUSIC_CONTEXTS:
		return
	var choices := track_choices()
	var clamped := clampi(index, 0, maxi(0, track_count(context) - 1))
	choices[context] = clamped
	SaveManager.set_setting("music_tracks", choices)
	preview_track(context, clamped)


## Plays a place's track for a few seconds. With no index it previews that
## place's saved choice. Calling it again restarts the preview from the top.
func preview_track(context: String, index: int = -1) -> void:
	if _lite or music_player == null or not context in MUSIC_CONTEXTS:
		return
	if index < 0:
		index = selected_index(context)
	index = clampi(index, 0, maxi(0, track_count(context) - 1))
	var next := _stream_for(context, index)
	if next == null:
		return
	_preview_context = context
	_preview_index = index
	_preview_left = PREVIEW_SECONDS
	music_player.stop()
	music_player.stream = next
	music_player.play()
	apply_volumes()
	preview_changed.emit()


## Ends a preview (if any) and returns to the current place's saved track.
func stop_preview() -> void:
	if _preview_context == "":
		return
	_preview_context = ""
	_preview_index = -1
	_preview_left = 0.0
	_apply_track(false)
	preview_changed.emit()


func is_previewing(context: String = "") -> bool:
	if _preview_context == "":
		return false
	return context == "" or _preview_context == context


func _apply_track(restart: bool) -> void:
	if music_player == null:
		return
	var context := current_track_key()
	var next := _stream_for(context, selected_index(context))
	if next == null:
		return
	if not restart and music_player.stream == next and music_player.playing:
		return
	music_player.stream = next
	music_player.play()
	apply_volumes()


func apply_volumes() -> void:
	var music: float = float(SaveManager.setting("music", 0.55))
	var sfx: float = float(SaveManager.setting("sfx", 0.8))
	_sfx_db = _db(sfx)
	if music_player:
		music_player.volume_db = _db(music)
		music_player.stream_paused = music <= 0.001
	for p in _sfx_players:
		p.volume_db = _sfx_db


func _db(linear: float) -> float:
	if linear <= 0.0001:
		return -80.0
	return linear_to_db(clampf(linear, 0.0, 1.0))


func play(name: String) -> void:
	if not _streams.has(name) or _sfx_players.is_empty():
		return
	var p := _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	p.stream = _streams[name]
	p.volume_db = _sfx_db
	p.play()

# ------------------------------------------------------------ generation

func _build_streams() -> void:
	_streams["move"] = _blip(420.0, 460.0, 0.045, 0.16)
	_streams["rotate"] = _blip(560.0, 700.0, 0.055, 0.18)
	_streams["lock"] = _blip(240.0, 180.0, 0.09, 0.22)
	_streams["hold"] = _blip(660.0, 520.0, 0.06, 0.16)
	_streams["drop"] = _blip(180.0, 120.0, 0.09, 0.28, "triangle")
	_streams["levelup"] = _seq([[523.25, 0.09], [659.25, 0.09], [783.99, 0.14]], 0.22)
	_streams["clear"] = _seq([[523.25, 0.05], [659.25, 0.05], [783.99, 0.09]], 0.22)
	_streams["tetris"] = _seq([[523.25, 0.07], [659.25, 0.07], [783.99, 0.07], [1046.5, 0.16]], 0.26)
	_streams["powerup"] = _seq([[659.25, 0.06], [880.0, 0.06], [1174.66, 0.05], [1318.51, 0.14]], 0.24)
	_streams["milestone"] = _seq([[523.25, 0.12], [659.25, 0.12], [783.99, 0.12], [1046.5, 0.12], [1318.5, 0.3]], 0.24)
	_streams["gameover"] = _seq([[392.0, 0.16], [329.63, 0.16], [261.63, 0.16], [196.0, 0.42]], 0.25, "triangle")
	_streams["win"] = _seq([[523.25, 0.10], [659.25, 0.10], [783.99, 0.10], [1046.5, 0.10], [1318.5, 0.10], [1567.98, 0.34]], 0.26)
	_streams["garbage"] = _seq([[98.0, 0.10], [82.41, 0.10], [65.41, 0.16]], 0.30, "triangle")
	_streams["test"] = _seq([[523.25, 0.14], [659.25, 0.14], [783.99, 0.14], [1046.5, 0.32]], 0.45)


# ------------------------------------------------------------ output device

## The output device saved in the settings, without checking whether it is
## still plugged in. Always returns a non-empty device name.
func saved_output_device() -> String:
	var raw: Variant = SaveManager.setting("output_device", DEFAULT_OUTPUT_DEVICE)
	if typeof(raw) != TYPE_STRING:
		return DEFAULT_OUTPUT_DEVICE
	var name := (raw as String).strip_edges()
	return name if not name.is_empty() else DEFAULT_OUTPUT_DEVICE


## Output devices currently offered by the audio driver, with "Default" first.
func _available_output_devices() -> Array[String]:
	var out: Array[String] = []
	for d in AudioServer.get_output_device_list():
		var name := str(d)
		if not name.is_empty() and not out.has(name):
			out.append(name)
	if not out.has(DEFAULT_OUTPUT_DEVICE):
		out.push_front(DEFAULT_OUTPUT_DEVICE)
	return out


## Choices for the Settings dropdown. "Default" is always first; a saved device
## that has been unplugged stays at the end so the saved pick does not vanish.
func output_devices() -> Array[String]:
	var out := _available_output_devices()
	var saved := saved_output_device()
	if not out.has(saved):
		out.append(saved)
	return out


## Device actually in use. A saved device that is no longer connected falls
## back to the system default instead of sending audio nowhere.
func active_output_device() -> String:
	var saved := saved_output_device()
	if saved == DEFAULT_OUTPUT_DEVICE or _available_output_devices().has(saved):
		return saved
	return DEFAULT_OUTPUT_DEVICE


## Routes audio to the saved output device. Called at startup and whenever the
## "output_device" setting changes. Returns the device that is now active.
func apply_output_device() -> String:
	var wanted := active_output_device()
	# Only touch the driver when something changes: the setter logs a warning
	# for a no-op or unknown device and restarts the audio thread.
	if AudioServer.get_output_device() != wanted:
		AudioServer.set_output_device(wanted)
	return wanted


## Called by SaveManager when settings.output_device changes: switches device
## and plays a short chime so the player immediately hears where sound went.
func on_output_device_changed() -> void:
	apply_output_device()
	test_sound()


## Plays a short, deliberately loud chime so the player can confirm their
## output device is working. Bypasses the SFX volume slider.
func test_sound() -> void:
	if not _streams.has("test") or _sfx_players.is_empty():
		return
	var p := _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	p.stream = _streams["test"]
	p.volume_db = 0.0
	p.play()


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func _blip(f0: float, f1: float, duration: float, volume: float, wave := "square") -> AudioStreamWAV:
	var n := int(duration * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, t)
		phase += freq / float(RATE)
		var value := _wave(phase, wave)
		var env := minf(1.0, t * 18.0) * pow(1.0 - t, 1.5)
		samples[i] = value * env * volume
	return _wav(samples)


func _seq(notes: Array, volume: float, wave := "square") -> AudioStreamWAV:
	var total := 0
	for note in notes:
		total += int(float(note[1]) * RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var cursor := 0
	for note in notes:
		var freq: float = note[0]
		var n := int(float(note[1]) * RATE)
		var phase := 0.0
		for i in range(n):
			var t := float(i) / float(n)
			phase += freq / float(RATE)
			var env := minf(1.0, t * 25.0) * pow(1.0 - t, 1.2)
			samples[cursor + i] = _wave(phase, wave) * env * volume
		cursor += n
	return _wav(samples)


func _wave(phase: float, wave: String) -> float:
	var p := fmod(phase, 1.0)
	if wave == "triangle":
		return 2.0 * absf(2.0 * p - 1.0) - 1.0
	if wave == "sine":
		return sin(phase * TAU)
	return 1.0 if p < 0.5 else -1.0
