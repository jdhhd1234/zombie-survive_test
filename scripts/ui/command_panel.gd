class_name CommandPanel
extends HudPanel
## 오른쪽 명령 창. 지원, 공군, 건설을 탭으로 나눠 한 번에 하나만 보여 준다.

enum Tab { SUPPORT, AIR, BUILD }

const NAMES: Array[String] = ["지원", "공군", "건설"]
const ICONS: Array[HudIcon.Kind] = [
    HudIcon.Kind.SHELL, HudIcon.Kind.JET, HudIcon.Kind.WRENCH,
]

var support := SupportBar.new()
var air := AirPanel.new()
var build := BuildPanel.new()

var _tabs: Array[Button] = []
var _pages: Array[Control] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 7)
    add_child(column)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 4)
    column.add_child(row)
    for tab in NAMES.size():
        var button := HudStyle.command_button(Vector2(0.0, 28.0))
        button.toggle_mode = true
        button.text = "      " + NAMES[tab]
        button.pressed.connect(open.bind(tab))
        var icon := HudIcon.new(ICONS[tab], 14.0, HudStyle.ACCENT)
        button.add_child(icon)
        icon.position = Vector2(10.0, 7.0)
        row.add_child(button)
        _tabs.append(button)
    _pages = [support, air, build]
    for page in _pages:
        column.add_child(page)
    support.setup()
    air.setup()
    build.setup()
    open(Tab.SUPPORT)


func open(tab: Tab) -> void:
    for i in _pages.size():
        _pages[i].visible = i == tab
        _tabs[i].set_pressed_no_signal(i == tab)
