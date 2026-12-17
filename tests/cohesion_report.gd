extends SceneTree
## 분대 크기별로 같은 수의 병사가 흩어져 싸울 때와 뭉쳐 싸울 때를 비교한다.
## 실행: godot --headless --path . --script res://tests/cohesion_report.gd
## 좀비 배율 바꾸기: ... --script res://tests/cohesion_report.gd -- 2

const DUEL := preload("res://tests/cohesion_duel.gd")
const SIZES: Array[int] = [1, 2, 4, 8, 16, 32]
const DEFAULT_RATIO: int = 3
const SEEDS: int = 8


var _ratio: int = DEFAULT_RATIO


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if not args.is_empty() and args[0].is_valid_int():
        _ratio = maxi(1, args[0].to_int())
    print("병사 n명 vs 좀비 %d·n마리, 시드 %d개 평균" % [_ratio, SEEDS])
    print("n    | 흩어짐: 생존율  처치/병사 | 뭉침: 생존율  처치/병사")
    for size in SIZES:
        var lone := _average(size, true)
        var group := _average(size, false)
        print("%-4d |        %5.0f%%   %6.2f   |      %5.0f%%   %6.2f" % [
            size, lone.survival * 100.0, lone.kills,
            group.survival * 100.0, group.kills])
    quit()


func _average(size: int, spread: bool) -> Dictionary:
    var survival := 0.0
    var kills := 0.0
    for seed_value in SEEDS:
        var result := DUEL.run(size, _ratio, spread, seed_value + 1)
        survival += float(result.survivors) / size
        kills += float(result.kills) / size
    return {"survival": survival / SEEDS, "kills": kills / SEEDS}
