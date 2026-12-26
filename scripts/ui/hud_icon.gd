class_name HudIcon
extends Control
## 코드로 그리는 작은 그림 문자. 자리는 0~1로 적고 칸 크기에 맞춰 늘린다.

enum Kind {
    BULLET, SHELL, FUEL, CRATE, INFECTION, PEOPLE, SHIELD, JET, BOMB,
    WRENCH, FLAG, CLOCK, HELICOPTER, MOVE,
}

const STROKE: float = 0.09  # 칸 크기에 대한 선 굵기

var kind: Kind
var color: Color


func _init(icon: Kind, side: float, tint: Color) -> void:
    kind = icon
    color = tint
    custom_minimum_size = Vector2.ONE * side
    size_flags_vertical = Control.SIZE_SHRINK_CENTER
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
    match kind:
        Kind.BULLET:
            for x: float in [0.22, 0.5, 0.78]:
                _fill([x - 0.09, 0.85, x - 0.09, 0.4, x, 0.12, x + 0.09, 0.4,
                        x + 0.09, 0.85])
        Kind.SHELL:
            _fill([0.34, 0.72, 0.34, 0.38, 0.5, 0.06, 0.66, 0.38, 0.66, 0.72])
            _fill([0.28, 0.78, 0.72, 0.78, 0.72, 0.92, 0.28, 0.92])
        Kind.FUEL:
            _fill([0.5, 0.06, 0.76, 0.5, 0.74, 0.74, 0.5, 0.92, 0.26, 0.74,
                    0.24, 0.5])
        Kind.CRATE:
            _line([0.12, 0.18, 0.88, 0.18, 0.88, 0.86, 0.12, 0.86, 0.12, 0.18])
            _line([0.12, 0.18, 0.88, 0.86])
            _line([0.88, 0.18, 0.12, 0.86])
        Kind.INFECTION:
            _ring(Vector2(0.5, 0.5), 0.17)
            for i in 6:
                var arm := Vector2.from_angle(TAU * i / 6.0)
                var from := Vector2.ONE * 0.5 + arm * 0.2
                var to := Vector2.ONE * 0.5 + arm * 0.4
                _line([from.x, from.y, to.x, to.y])
        Kind.PEOPLE:
            _dot(Vector2(0.34, 0.3), 0.14)
            _dot(Vector2(0.7, 0.34), 0.11)
            _fill([0.1, 0.88, 0.14, 0.56, 0.54, 0.56, 0.58, 0.88])
            _fill([0.62, 0.88, 0.6, 0.54, 0.86, 0.54, 0.92, 0.88])
        Kind.SHIELD:
            _line([0.5, 0.08, 0.86, 0.22, 0.8, 0.62, 0.5, 0.92, 0.2, 0.62,
                    0.14, 0.22, 0.5, 0.08])
        Kind.JET:
            _fill([0.5, 0.04, 0.58, 0.36, 0.95, 0.64, 0.95, 0.72, 0.58, 0.64,
                    0.56, 0.8, 0.7, 0.92, 0.3, 0.92, 0.44, 0.8, 0.42, 0.64,
                    0.05, 0.72, 0.05, 0.64, 0.42, 0.36])
        Kind.BOMB:
            _fill([0.5, 0.95, 0.34, 0.74, 0.34, 0.4, 0.44, 0.26, 0.56, 0.26,
                    0.66, 0.4, 0.66, 0.74])
            _line([0.3, 0.08, 0.5, 0.26, 0.7, 0.08])
        Kind.WRENCH:
            _line([0.24, 0.84, 0.62, 0.42])
            _ring(Vector2(0.7, 0.3), 0.17)
        Kind.FLAG:
            _line([0.26, 0.08, 0.26, 0.94])
            _fill([0.3, 0.1, 0.86, 0.28, 0.3, 0.5])
        Kind.CLOCK:
            _ring(Vector2(0.5, 0.5), 0.38)
            _line([0.5, 0.26, 0.5, 0.52, 0.68, 0.6])
        Kind.HELICOPTER:
            _line([0.06, 0.2, 0.94, 0.2])
            _line([0.5, 0.2, 0.5, 0.36])
            _fill([0.24, 0.5, 0.4, 0.34, 0.66, 0.36, 0.96, 0.44, 0.96, 0.52,
                    0.66, 0.62, 0.56, 0.74, 0.34, 0.74])
        Kind.MOVE:
            _line([0.1, 0.5, 0.86, 0.5])
            _line([0.58, 0.22, 0.86, 0.5, 0.58, 0.78])


func _points(values: Array) -> PackedVector2Array:
    var points: PackedVector2Array = []
    for i in range(0, values.size(), 2):
        points.append(Vector2(values[i], values[i + 1]) * size)
    return points


func _fill(values: Array) -> void:
    draw_colored_polygon(_points(values), color)


func _line(values: Array) -> void:
    draw_polyline(_points(values), color, size.x * STROKE, true)


func _dot(at: Vector2, radius: float) -> void:
    draw_circle(at * size, radius * size.x, color)


func _ring(at: Vector2, radius: float) -> void:
    draw_arc(at * size, radius * size.x, 0.0, TAU, 20, color,
            size.x * STROKE, true)
