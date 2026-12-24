class_name SmoothGuard
extends RefCounted
## Matt's rule: always smooth. When frames run long the 3D picture is drawn a little smaller and scaled
## up (buttons and text stay sharp). It creeps back once there is room. A size that just failed is left
## alone for a while, then tried again, so one hot spell never blurs the whole session.

const SLOW := 1.0 / 57.0
const ROOMY := 1.0 / 72.0
const LOWEST := 0.6

var scale := 1.0
var _sum := 0.0
var _n := 0
var _good := 0
var _cap := 1.0
var _wait := 2.0


## Real seconds since the last frame. Returns true when `scale` changed.
func tick(dt: float) -> bool:
	_wait -= dt
	# Skip start-up, and one-off hitches such as loading or switching apps.
	if _wait > 0.0 or dt > 0.1:
		return false
	_sum += dt
	_n += 1
	if _sum < 1.0:
		return false
	var avg := _sum / _n
	_sum = 0.0
	_n = 0
	if avg > SLOW:
		_good = 0
		_cap = maxf(LOWEST, scale - 0.05)
		var next := maxf(LOWEST, scale - (0.15 if avg > 1.0 / 45.0 else 0.08))
		_wait = 0.4
		var changed := next < scale
		scale = next
		return changed
	_good = _good + 1 if avg < ROOMY else 0
	# Every 20 good seconds, allow one step more than what failed before.
	if _good > 0 and _good % 20 == 0:
		_cap = minf(1.0, _cap + 0.05)
	if _good >= 6 and _good % 3 == 0 and scale < _cap - 0.01:
		scale = minf(_cap, scale + 0.05)
		return true
	return false
