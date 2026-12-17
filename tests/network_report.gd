extends SceneTree
## 같은 수의 병사를 배치, 연결, 지휘만 바꿔 싸우게 한다.
## 실행: godot --headless --path . --script res://tests/network_report.gd
## 좀비 배율 바꾸기: ... --script res://tests/network_report.gd -- 2

const DUEL := preload("res://tests/network_duel.gd")
const SIZES: Array[int] = [4, 8, 16, 32]
const DEFAULT_RATIO: int = 2
const SEEDS: int = 8
const WIDE_LINKED: float = 10.0  # 이웃끼리 목소리가 닿는다
const WIDE_CUT: float = 14.0  # 이웃끼리 목소리가 닿지 않는다


var _ratio: int = DEFAULT_RATIO


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if not args.is_empty() and args[0].is_valid_int():
        _ratio = maxi(1, args[0].to_int())
    print("병사 n명 vs 좀비 %d·n마리, 시드 %d개 평균. 생존율 / 처치÷병사"
            % [_ratio, SEEDS])
    print("n  | 흩어짐      | 통신끔      | 지휘끔      | 지휘켬"
            + "      | 10m 지휘켬  | 14m 지휘켬")
    var tight := Balance.SQUAD_SPACING
    # 간격, 통신, 흩어짐, 지휘
    var cases := [
        [tight, false, true, false],
        [tight, false, false, false],
        [tight, true, false, false],
        [tight, true, false, true],
        [WIDE_LINKED, true, false, true],
        [WIDE_CUT, true, false, true],
    ]
    for size in SIZES:
        var cells: PackedStringArray = []
        for case in cases:
            var result := _average(size, case)
            cells.append("%3.0f%% %5.2f" % [
                result.survival * 100.0, result.kills])
        print("%-2d | %s" % [size, " | ".join(cells)])
    quit()


func _average(size: int, case: Array) -> Dictionary:
    var survival := 0.0
    var kills := 0.0
    for seed_value in SEEDS:
        var result := DUEL.run(size, _ratio, case[0], case[1],
                seed_value + 1, case[2], case[3])
        survival += float(result.survivors) / size
        kills += float(result.kills) / size
    return {"survival": survival / SEEDS, "kills": kills / SEEDS}
