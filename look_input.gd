extends RefCounted
## Keep absolute cursor jumps out of the relative look stream.
const MAX_DELTA_DESKTOP := 185.0
const MAX_DELTA_TOUCH := 155.0
const MAX_TURN_PER_TICK := 0.29
const HOLD_AFTER_EDGE_MS := 80

var _pending_px := Vector2.ZERO
var _ignore_until := 0
var _mouse_locked := false

func clear(now_ms: int, locked: bool = false) -> void:
    _pending_px = Vector2.ZERO
    _ignore_until = now_ms + HOLD_AFTER_EDGE_MS
    _mouse_locked = locked

func mouse(delta_px: Vector2, now_ms: int, view_px: Vector2) -> void:
    if not _mouse_locked or now_ms < _ignore_until or not delta_px.is_finite(): return
    # Lock/focus transitions and browser cursor warps can report hundreds of pixels in one event.
    var plausible := clampf(minf(view_px.x, view_px.y) * .29, MAX_DELTA_DESKTOP, 265.0)
    if delta_px.length() > plausible: return
    _pending_px = (_pending_px + delta_px).limit_length(310.0)

func touch(delta_px: Vector2, now_ms: int) -> void:
    if now_ms < _ignore_until or not delta_px.is_finite() or delta_px.length() > MAX_DELTA_TOUCH: return
    _pending_px = (_pending_px + delta_px).limit_length(250.0)

func take(radians_per_pixel: float) -> Vector2:
    var delta := _pending_px
    _pending_px = Vector2.ZERO
    if not is_finite(radians_per_pixel) or radians_per_pixel <= 0.0:
        return Vector2.ZERO
    # Do not carry discarded backlog to the next frame; camera must stop when the input stops.
    return delta.limit_length(MAX_TURN_PER_TICK / radians_per_pixel)
