extends Control

const LOD_MIN_PIXELS: Array[float] = [200.0, 90.0, 35.0, 14.0, 0.0]
const LOD_CAPACITIES: Array[int] = [12, 60, 300, 1000, 3000]
const UNIT_COUNT: int = 5000

@onready var result_label: Label = $ResultLabel


func _ready() -> void:
    var lod_system := UnitLodSystem.new()
    lod_system.configure(
        PackedFloat32Array(LOD_MIN_PIXELS),
        PackedInt32Array(LOD_CAPACITIES),
    )

    # 모든 유닛이 가까이 몰린 상황. 상한만큼 LOD가 채워져야 한다.
    var screen_pixels := PackedFloat32Array()
    screen_pixels.resize(UNIT_COUNT)
    screen_pixels.fill(500.0)

    var start_usec := Time.get_ticks_usec()
    var lods := lod_system.select_lods(screen_pixels)
    var elapsed_usec := Time.get_ticks_usec() - start_usec

    var counts: Array[int] = []
    for lod in UnitLodSystem.LOD_COUNT:
        counts.append(lods.count(lod))

    var status := "OK" if counts == LOD_CAPACITIES else "FAIL"
    result_label.text = "GDExtension %s\nLOD: %s\n%d units, %d us" % [
        status, counts, UNIT_COUNT, elapsed_usec,
    ]
    print(result_label.text)
