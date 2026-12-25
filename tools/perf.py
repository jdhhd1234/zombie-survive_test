"""ZUnion 성능 측정 도구. C++을 고치기 전과 후를 표로 비교한다.

    python tools/perf.py save            지금 빌드를 "전"으로 저장한다
    (C++을 고치고 .\\build.ps1)
    python tools/perf.py                 전과 후를 번갈아 재서 비교한다

    python tools/perf.py now             비교하지 않고 지금 빌드만 잰다
    python tools/perf.py -z 10000 70000  좀비 수를 바꾼다
    python tools/perf.py -r 4            더 여러 번 재서 오차를 줄인다

구간 시간은 set_profiling이 있는 빌드에서만 나온다. GDScript는 "전"에도 지금 것을 쓴다.
표는 build/profile/last.md에도 마크다운으로 남는다.
"""

import argparse
import filecmp
import json
import os
import shutil
import subprocess
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DLL = ROOT / "bin" / "libzunion.windows.template_debug.x86_64.dll"
STORE = ROOT / "build" / "profile"
BEFORE = STORE / "before.dll"
AFTER = STORE / "after.dll"
NOTE = STORE / "before.txt"
REPORT = STORE / "last.md"
GODOT = (
    Path.home() / "Desktop" / "Godot_v4.7.2-stable_win64.exe"
    / "Godot_v4.7.2-stable_win64_console.exe"
)
TIMEOUT = 300

ROWS = [
    ("frame", "한 프레임 전체"),
    ("worst", "  느린 프레임 (95%)"),
    ("move", "이동"),
    ("path", "  그중 길찾기"),
    ("grid", "활성 표시, 격자"),
    ("pairs", "이웃 쌍 찾기"),
    ("separate", "겹침 풀기"),
    ("walls", "벽·차량 충돌"),
    ("combat", "전투 AI"),
    ("cohesion", "병사 대형"),
    ("vision", "시야"),
    ("render", "그리기 준비 (LOD)"),
    ("rest", "나머지 (GDScript 등)"),
]
COUNTS = [
    ("active", "활성 유닛"),
    ("pair_count", "가까운 쌍"),
    ("path_count", "길 물은 횟수"),
]
TINY = 0.05  # 이보다 짧은 구간(ms)은 변화율을 말하지 않는다


def run_once(zombies):
    """지금 bin에 있는 빌드로 전투를 한 번 돌린다."""
    godot = os.environ.get("GODOT", str(GODOT))
    command = [
        godot, "--headless", "--path", str(ROOT),
        "--script", "res://tools/perf_scene.gd", "--", str(zombies),
    ]
    done = subprocess.run(
        command, capture_output=True, text=True, encoding="utf-8",
        errors="replace", timeout=TIMEOUT, check=False,
    )
    for line in done.stdout.splitlines():
        if line.startswith("PERF "):
            return json.loads(line[5:])
    sys.exit("측정에 실패했습니다.\n" + done.stdout[-2000:] + done.stderr[-2000:])


def recover():
    """지난 비교가 중간에 끊겨 bin에 "전" 빌드가 남았으면 되돌린다."""
    if not AFTER.exists():
        return
    if BEFORE.exists() and filecmp.cmp(DLL, BEFORE, shallow=False):
        shutil.copy2(AFTER, DLL)
        print("지난 측정이 중간에 끊겨 bin의 빌드를 되돌렸습니다.")
    AFTER.unlink()


def save():
    """지금 빌드를 비교 기준으로 남긴다."""
    commit = subprocess.run(
        ["git", "-C", str(ROOT), "log", "-1", "--format=%h %s"],
        capture_output=True, text=True, encoding="utf-8", check=False,
    ).stdout.strip()
    shutil.copy2(DLL, BEFORE)
    NOTE.write_text(f"커밋 {commit} 무렵에 저장한 빌드", encoding="utf-8")
    print(f"지금 빌드를 '전'으로 저장했습니다. (커밋 {commit} 무렵)")


def compare(zombies, repeat):
    """전과 후를 번갈아 잰다. PC가 느려지고 빨라지는 영향이 양쪽에 고루 간다."""
    before, after = [], []
    shutil.copy2(DLL, AFTER)
    try:
        for turn in range(repeat):
            order = [(BEFORE, before), (AFTER, after)]
            if turn % 2 == 1:
                order.reverse()
            for build, results in order:
                shutil.copy2(build, DLL)
                results.append(run_once(zombies))
    finally:
        shutil.copy2(AFTER, DLL)
        AFTER.unlink()
    return before, after


def pick(results, key):
    """이 구간을 잰 값들. 구간 측정이 없는 옛 빌드면 비어 있다."""
    return [result[key] for result in results if key in result]


def span(values, digits):
    """여러 번 잰 값을 "3.4~3.5"처럼 적는다."""
    if not values:
        return "-"
    low = f"{min(values):,.{digits}f}"
    high = f"{max(values):,.{digits}f}"
    if low == high:
        return low
    return f"{low}~{high}"


def change(before, after):
    """평균의 변화율. 잰 범위가 겹치면 차이가 있다고 하지 않는다."""
    if not before or not after:
        return "-"
    old = sum(before) / len(before)
    new = sum(after) / len(after)
    if max(old, new) < TINY:
        return "-"
    overlap = min(before) <= max(after) and min(after) <= max(before)
    if overlap:
        return "차이 없음"
    if old == 0.0:
        return "새로 생김"
    return f"{(new - old) / old:+.0%}"


def make_table(before, after):
    """[제목 줄, 줄, ...]. before가 비었으면 지금 값만 담는다."""
    header = ["구간 (ms)", "지금"]
    if before:
        header = ["구간 (ms)", "전", "후", "변화"]
    table = [header]
    for rows, digits in ((ROWS, 2), (COUNTS, 0)):
        for key, label in rows:
            new = pick(after, key)
            old = pick(before, key)
            if not new and not old:
                continue
            line = [label, span(new, digits)]
            if before:
                line = [label, span(old, digits), span(new, digits),
                        change(old, new)]
            table.append(line)
    return table


def width(text):
    """터미널에서 차지하는 칸 수. 한글은 두 칸이다."""
    return sum(1 + (unicodedata.east_asian_width(c) in "WF") for c in text)


def draw(table):
    """상자 표로 만든다."""
    sizes = [max(width(row[i]) for row in table) for i in range(len(table[0]))]
    bars = ["─" * (size + 2) for size in sizes]
    lines = ["┌" + "┬".join(bars) + "┐"]
    for number, row in enumerate(table):
        cells = [
            f" {cell}{' ' * (size - width(cell))} "
            for cell, size in zip(row, sizes)
        ]
        lines.append("│" + "│".join(cells) + "│")
        if number == 0:
            lines.append("├" + "┼".join(bars) + "┤")
    lines.append("└" + "┴".join(bars) + "┘")
    return "\n".join(lines)


def to_markdown(table):
    """문서에 붙여 넣을 표로 만든다."""
    lines = ["| " + " | ".join(cell.strip() for cell in row) + " |"
             for row in table]
    lines.insert(1, "|" + "---|" * len(table[0]))
    return "\n".join(lines)


def judge(before, after):
    """전투 결과(모든 좀비의 위치)가 그대로인지 말한다."""
    old = {result["places"] for result in before}
    new = {result["places"] for result in after}
    if len(new) > 1 or len(old) > 1:
        return "주의: 같은 빌드인데 결과가 매번 다릅니다. 난수나 순서를 확인하세요."
    if not before:
        return "같은 빌드의 결과가 매번 같습니다."
    if old == new:
        return "좀비 위치: 전과 완전히 같습니다. 움직임은 바뀌지 않았습니다."
    return ("좀비 위치: 전과 다릅니다. 움직임이 바뀌었으니 의도한 변화인지 "
            "확인하세요. 전투가 달라져 시간도 그 영향을 받습니다.")


def main():
    """명령을 읽고 실행한다."""
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("command", nargs="?", default="compare",
                        choices=["compare", "save", "now"])
    parser.add_argument("-z", "--zombies", type=int, nargs="+",
                        default=[10000])
    parser.add_argument("-r", "--repeat", type=int, default=2)
    options = parser.parse_args()
    if options.repeat < 1:
        parser.error("반복 횟수는 1 이상이어야 합니다.")
    STORE.mkdir(parents=True, exist_ok=True)
    recover()
    if not DLL.exists():
        sys.exit("빌드가 없습니다. 먼저 .\\build.ps1을 실행하세요.")
    if options.command == "save":
        save()
        return
    if options.command == "compare":
        if not BEFORE.exists():
            sys.exit("비교할 '전' 빌드가 없습니다. 고치기 전에 "
                     "python tools/perf.py save를 실행하세요.")
        if filecmp.cmp(DLL, BEFORE, shallow=False):
            print("전과 후가 같은 빌드입니다. 오차가 얼마인지 볼 때만 쓰세요.")
        print("전: " + NOTE.read_text(encoding="utf-8"))

    report = []
    for zombies in options.zombies:
        before = []
        if options.command == "compare":
            before, after = compare(zombies, options.repeat)
        else:
            after = [run_once(zombies) for _ in range(options.repeat)]
        table = make_table(before, after)
        title = f"유닛 {after[0]['units']:,} (빌드마다 {options.repeat}번 측정)"
        verdict = judge(before, after)
        if options.repeat == 1:
            verdict = ("한 번만 재서 오차를 알 수 없습니다. 작은 변화는 믿지 "
                       "마세요.\n" + verdict)
        print(f"\n{title}\n{draw(table)}\n{verdict}", flush=True)
        report.append(f"### {title}\n\n{to_markdown(table)}\n\n{verdict}\n")
    REPORT.write_text("\n".join(report), encoding="utf-8")
    print(f"\n마크다운 표: {REPORT}")


if __name__ == "__main__":
    main()
