class_name HudPanel
extends PanelContainer
## 네 모서리에 금색 꺾쇠를 두른 창. HUD와 작전 지도의 모든 창이 쓴다.

const ARM: float = 11.0
const THICK: float = 2.0


func _draw() -> void:
    for corner: Vector2 in [
        Vector2.ZERO, Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2.ONE,
    ]:
        var at := corner * size
        var inward := Vector2.ONE - corner * 2.0
        draw_line(at, at + Vector2(ARM * inward.x, 0.0),
                HudStyle.ACCENT, THICK)
        draw_line(at, at + Vector2(0.0, ARM * inward.y),
                HudStyle.ACCENT, THICK)
