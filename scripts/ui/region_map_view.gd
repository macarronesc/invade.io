extends RefCounted
class_name RegionMapView

## RegionMapView: utilidades compartidas para los mapas interactivos del menú
## (PlayTab e InvasionPage): anillo de selección animado y temporizador de reposo.

const ACTIVE_ANIMATION_SECONDS := 5.0
const REDRAW_INTERVAL := 0.05

## Dibuja el anillo dorado pulsante sobre el nodo seleccionado del mapa.
static func draw_selection_ring(canvas: CanvasItem, center: Vector2, base_radius: float, pulse_time: float) -> void:
	var r := base_radius + sin(pulse_time) * 3.0
	canvas.draw_circle(center, r, Color(UIThemeHelper.colors.gold, 0.14))
	canvas.draw_arc(center, r, 0, TAU, 48, UIThemeHelper.colors.gold, 4.0, true)

## Devuelve true si el evento de entrada debe reactivar la animación en reposo.
static func is_wake_input(event: InputEvent) -> bool:
	return event is InputEventScreenDrag \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventKey and event.pressed)
