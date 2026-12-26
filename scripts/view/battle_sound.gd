class_name BattleSound
extends Node3D
## 총과 포의 효과음(CC0, assets/sounds/SOURCES.md). 소리 수백 개가 한꺼번에 나지 않게
## 종류마다 간격을 두고, 화면에 가까운 것부터 고른다.

enum Kind {
    RIFLE, MACHINE_GUN, CANNON, BLAST, COLLAPSE, AUTOCANNON, JET,
    BOMB,
}

const ROOT: String = "res://assets/sounds/"
const FILES: Array = [
    ["rifle_1", "rifle_2", "rifle_3"], ["machine_gun_1", "machine_gun_2"],
    ["cannon_1"], ["blast_1", "blast_2"],
    ["blast_2"], ["machine_gun_2"], ["blast_2"],
    ["blast_1", "blast_2"],
]
# 다음 소리까지(초)
const GAPS: Array[float] = [0.045, 0.085, 0.15, 0.12, 0.3, 0.12, 0.5, 0.06]
const VOLUMES: Array[float] = [-9.0, -7.0, 2.0, 0.0, 4.0, 0.0, 2.0, 9.0]  # dB
# 무너지는 소리, 기관포, 제트기, 항공 폭탄은 있는 소리를 낮게 깐다
const PITCHES: Array[float] = [1.0, 1.0, 1.0, 1.0, 0.45, 0.62, 0.3, 0.55]
# 줄지 않고 들리는 거리
const REACHES: Array[float] = [30.0, 38.0, 80.0, 75.0, 90.0, 55.0, 200.0, 260.0]
const VOICES: Array[int] = [10, 6, 3, 6, 3, 4, 2, 8]
const MAX_RANGE: float = 900.0
const VOLLEY: int = 3  # 한 전투 단계에서 소리 낼 소총 수

var _players: Array = []  # 종류마다 AudioStreamPlayer3D 목록
var _next: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
var _quiet: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _waiting: Array[Vector3] = []  # 소총 소리를 낼 곳
var _delays: Array[float] = []


func _ready() -> void:
    for kind in FILES.size():
        var stream := AudioStreamRandomizer.new()
        for file: String in FILES[kind]:
            stream.add_stream(-1, load(ROOT + file + ".ogg"))
        stream.random_pitch = 1.12
        stream.random_volume_offset_db = 2.0
        var voices: Array[AudioStreamPlayer3D] = []
        for i in VOICES[kind]:
            var player := AudioStreamPlayer3D.new()
            player.stream = stream
            player.volume_db = VOLUMES[kind]
            player.pitch_scale = PITCHES[kind]
            player.unit_size = REACHES[kind]
            player.max_distance = MAX_RANGE
            add_child(player)
            voices.append(player)
        _players.append(voices)


func play(kind: Kind, at: Vector3) -> void:
    if _quiet[kind] > 0.0:
        return
    _quiet[kind] = GAPS[kind]
    var player: AudioStreamPlayer3D = _players[kind][_next[kind]]
    _next[kind] = (_next[kind] + 1) % VOICES[kind]
    player.position = at
    player.play()


## 같은 단계에 쏜 소총들. 가까운 몇 발만 조금씩 어긋나게 들려준다.
func volley(points: Array[Vector3]) -> void:
    var camera := get_viewport().get_camera_3d()
    if camera == null:
        return
    var ear := camera.global_position
    points.sort_custom(func(a: Vector3, b: Vector3) -> bool:
        return (a.distance_squared_to(ear) < b.distance_squared_to(ear)))
    for i in mini(VOLLEY, points.size()):
        _waiting.append(points[i])
        _delays.append(randf() * Balance.SIM_STEP)


func _process(delta: float) -> void:
    for kind in _quiet.size():
        _quiet[kind] = maxf(0.0, _quiet[kind] - delta)
    for i in range(_waiting.size() - 1, -1, -1):
        _delays[i] -= delta
        if _delays[i] <= 0.0:
            play(Kind.RIFLE, _waiting[i])
            _waiting.remove_at(i)
            _delays.remove_at(i)
