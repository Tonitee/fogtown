class_name WebMouse
## Browser builds only: reads the mouse buttons straight from the page.
## Some browser + mouse combinations (seen on Windows) don't deliver a second
## button press to the game while the first one is held, e.g. left click
## while holding right mouse to aim. The page still reports the held buttons
## on every pointer/mouse event, so we track them in JavaScript and poll.

const SETUP := """
(function () {
	if (window.__fogMouse) return true;
	var s = { b: 0, l: 0, r: 0 };
	window.__fogMouse = s;
	function sync(e) {
		var nb = (e.buttons | 0);
		if ((nb & 1) && !(s.b & 1)) s.l++;
		if ((nb & 2) && !(s.b & 2)) s.r++;
		s.b = nb;
	}
	function down(e) {
		if (e.button === 0 && !(s.b & 1)) { s.l++; s.b |= 1; }
		if (e.button === 2 && !(s.b & 2)) { s.r++; s.b |= 2; }
		sync(e);
	}
	['pointerdown', 'mousedown'].forEach(function (t) { window.addEventListener(t, down, true); });
	['pointermove', 'mousemove', 'pointerup', 'mouseup'].forEach(function (t) { window.addEventListener(t, sync, true); });
	return true;
})()
"""

const POLL := "(function(){var s=window.__fogMouse;return s?(s.b+','+s.l+','+s.r):'';})()"


## Returns true when the browser hook is running.
static func setup() -> bool:
	if not OS.has_feature("web"):
		return false
	# JS booleans can come back as bool or int depending on the template.
	var ok = JavaScriptBridge.eval(SETUP, true)
	return (typeof(ok) == TYPE_BOOL or typeof(ok) == TYPE_INT) and bool(ok)


## {buttons, left_presses, right_presses} (press counters only ever go up),
## or an empty dictionary if the hook isn't available.
static func poll() -> Dictionary:
	var raw = JavaScriptBridge.eval(POLL, true)
	if typeof(raw) != TYPE_STRING or raw == "":
		return {}
	var parts: PackedStringArray = raw.split(",")
	return {"buttons": int(parts[0]), "left_presses": int(parts[1]), "right_presses": int(parts[2])}
