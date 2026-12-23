class_name TankPanel
extends PanelContainer
## 왼쪽 아래 전차 목록: 주포 장전, 이동 상태.

signal tank_pressed(tank_id: int)

var _rows: Array[Button] = []


func setup(tanks: Array[Tank]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 6)
    add_child(column)
    column.add_child(HudStyle.title("전차"))
    for i in tanks.size():
        var button := Button.new()
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.clip_text = true
        button.pressed.connect(tank_pressed.emit.bind(i))
        column.add_child(button)
        _rows.append(button)
    var help := Label.new()
    help.text = "Tab: 직접 조종   F: 주포 사격"
    help.add_theme_font_size_override("font_size", 13)
    column.add_child(help)


func refresh(tanks: Array[Tank], selection: TankSelection) -> void:
    for i in tanks.size():
        var tank := tanks[i]
        var cannon := "준비"
        if tank.reload > 0.0:
            cannon = "장전 %.1f초" % tank.reload
        elif tank.has_fire_order:
            cannon = "조준 중"
        var drive := "정지"
        if tank.is_moving():
            drive = "이동"
        _rows[i].text = "%s   %s %s   %s" % [
            tank.spec.display_name, tank.spec.cannon_name, cannon, drive]
        _rows[i].set_pressed_no_signal(selection.has(i))
