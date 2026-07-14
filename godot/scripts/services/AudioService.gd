# 音频服务（程序化合成音效，无需外部音频文件）
# 用AudioStreamWAV生成正弦波音调
class_name AudioService
extends Node

var _player: AudioStreamPlayer
var _bgm_player: AudioStreamPlayer   # 泛用 BGM 专用播放器（独立节点：loop 且不受程序化音效影响）

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_bgm_player = AudioStreamPlayer.new()
	add_child(_bgm_player)
	_bgm_player.bus = &"Master"   # BGM 走主总线（后续可独立为 Bgm bus）

# 生成正弦波AudioStreamWAV
func _generate_tone(freq: float, duration: float, volume: float = 0.3) -> AudioStreamWAV:
	var sample_rate = 44100
	var num_samples = int(sample_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)  # 16-bit mono
	for i in num_samples:
		var t = float(i) / sample_rate
		var sample = sin(t * freq * TAU) * volume * (1.0 - float(i) / num_samples)
		data.encode_s16(i * 2, int(sample * 32767))
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream

func play_tone(freq: float, duration: float, volume: float = 0.3) -> void:
	if not _player:
		return
	_player.stream = _generate_tone(freq, duration, volume)
	_player.play()

# 做菜完整音效序列
func play_cooking_sequence() -> void:
	play_tone(150, 0.3, 0.2)  # 下锅
	await get_tree().create_timer(0.4).timeout
	play_tone(200, 0.15, 0.15)  # 翻炒1
	await get_tree().create_timer(0.2).timeout
	play_tone(250, 0.1, 0.12)  # 翻炒2
	await get_tree().create_timer(0.3).timeout
	play_tone(880, 0.15, 0.25)  # 出锅叮
	await get_tree().create_timer(0.15).timeout
	play_tone(1320, 0.25, 0.2)  # 叮~

# 收银声
func play_coin() -> void:
	play_tone(523, 0.08, 0.2)
	await get_tree().create_timer(0.06).timeout
	play_tone(659, 0.08, 0.2)
	await get_tree().create_timer(0.06).timeout
	play_tone(784, 0.12, 0.2)

# 成功上行琶音
func play_success() -> void:
	play_tone(523, 0.1, 0.2)
	await get_tree().create_timer(0.1).timeout
	play_tone(659, 0.1, 0.2)
	await get_tree().create_timer(0.1).timeout
	play_tone(784, 0.1, 0.2)
	await get_tree().create_timer(0.1).timeout
	play_tone(1047, 0.2, 0.25)

# === 泛用 BGM（循环播放，开场后持续不停止）===
# 仅当当前未在播放时才启动，避免重复触发（节点3触发一次后，后续节点/玩法均不再调用 stop）
func play_bgm(path: String, fade_in_sec: float = 10.0) -> void:
	if _bgm_player.playing:
		return
	var stream = load(path) as AudioStream
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	_bgm_player.stream = stream
	if fade_in_sec > 0.0:
		_bgm_player.volume_db = -40.0          # 起点：近乎静音（约原音量 1/100）
		_bgm_player.play()
		var tw := create_tween()
		tw.tween_property(_bgm_player, "volume_db", 0.0, fade_in_sec)\
			.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN)
	else:
		_bgm_player.volume_db = 0.0
		_bgm_player.play()

func stop_bgm() -> void:
	_bgm_player.stop()
