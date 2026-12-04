# Modern UI mockups (not game code)

Python/PIL scripts that draw three candidate UI directions over real game frames.

1. Capture clean frames: copy `capture_frames.gd` to `tools/capture/` and run
   `OUT=/tmp/cap/a xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 30 -s res://tools/capture/capture_frames.gd`
   (and again with `FOG_TOUCH=1 OUT=/tmp/cap/t` for the phone layout).
2. Fonts: Inter (system) and Barlow Condensed (`npm pack @fontsource/barlow-condensed`, unpacked in /tmp/fonts).
3. `python3 dir_a.py OUT`, `dir_b.py OUT`, `dir_c.py OUT`, then `sheet.py`.
