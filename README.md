# Fogtown (working title)

A compact-world 3D RPG set in a single dense city, where the streets themselves are packed with things to do. The look is late-90s retro 3D: low-poly models, low-res textures, heavy fog, a low render resolution and a third-person camera.

**Play the latest build:** https://tonitee.github.io/fogtown/

## Status

Very early. Right now there is one test scene: a foggy city block where you can walk the protagonist around.

| Control | Action |
| --- | --- |
| WASD / arrow keys | Move |
| Shift | Run |
| Space | Jump |
| Click | Capture mouse to look around |
| Esc | Release mouse |

## Tech

- **Engine:** [Godot 4.5](https://godotengine.org/) with GDScript
- **Renderer:** Compatibility (WebGL 2), so the same project runs in browsers and on desktop
- **Targets:** web first (GitHub Pages), then PC on Steam, maybe mobile later

The web export is single-threaded (thread support off), because GitHub Pages can't send the COOP/COEP headers that threaded builds need.

## Project layout

```
project.godot        Project settings (480x270 internal resolution, nearest filtering)
scenes/main.tscn     Entry scene
scripts/main.gd      Builds the test city: fog, ground, streets, buildings
scripts/player.gd    Player controller, animation switching and third-person orbit camera
shaders/psx.gdshader Retro surface shader with vertex snapping
shaders/psx_textured.gdshader  Same look with a nearest-filtered texture (characters)
models/hero/         Protagonist: hero.glb (rig + idle/walk/run/jump) and its 128 px atlas
tools/hero/          Python scripts that generate the protagonist (see below)
export_presets.cfg   Web export preset
.github/workflows/   CI that exports the web build and deploys it to Pages
```

## Running locally

1. Install [Godot 4.5](https://godotengine.org/download) (standard build, not .NET).
2. Open Godot, click **Import**, and select this folder's `project.godot`.
3. Press **F5** to play.

## Deploying

Every push to `main` runs `.github/workflows/deploy-web.yml`, which exports the Web preset with Godot in headless mode and publishes it to GitHub Pages. In the repository settings, **Pages > Source** must be set to **GitHub Actions**.

## Rebuilding the protagonist

The protagonist is generated from code, not hand-modelled, so tweaks are edits to numbers:

- `tools/hero/palette.py`: the colours (skin, hair, beard, jacket, jeans and so on)
- `tools/hero/make_atlas.py`: paints the 128x128 texture (face, hair, colour swatches). Needs Pillow.
- `tools/hero/build_hero.py`: builds the mesh, rig and animations in Blender and exports `models/hero/hero.glb`

```
python3 tools/hero/make_atlas.py models/hero/hero_atlas.png
blender -b -P tools/hero/build_hero.py -- .        # or: python build_hero.py . with the bpy module
```

Add `--render <dir>` to `build_hero.py` to also render turnaround images for a reference sheet.
