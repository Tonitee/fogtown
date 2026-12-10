# Fogtown (working title)

A compact-world 3D RPG set in a single dense city, where the streets themselves are packed with things to do. The look is late-90s retro 3D: low-poly models, low-res textures, heavy fog, a low render resolution and a third-person camera.

**Play the latest build:** https://tonitee.github.io/fogtown/

## Status

Very early. Right now there is one test scene: a foggy city block where you can walk the protagonist around and test combat against three gangsters and a yurei.

| Control | Action |
| --- | --- |
| WASD / arrow keys | Move |
| Shift | Run |
| Space | Jump |
| Click | Capture mouse to look around |
| Right mouse | Aim over the shoulder: hold, or tap to toggle |
| Left mouse | Shoot |
| R | Reload |
| 1 / 2 or mouse wheel | Pistol / shotgun |
| Esc | Pause menu (resume, settings, controls, restart) |

### Your apartment

You start (and wake up after dying) in your starter flat on the first floor of the apartment block across the street from the deli: an empty main room with three moving boxes and a big window onto the street, a kitchen and a bathroom. Press **E** at the flat's front door to go down to the street, and **E** at the building's lobby door to go back up.

### Bikes

Shared bikes stand in two stations on the Harbor's riverside promenade, next to the red bike lane that runs between the shore road and the park. **E** at one takes it: you walk to its left side, step through the frame and sit. **W** pedals, **Shift** pedals hard, **S** brakes, **A/D** steer, **Space** rings the bell. **E** once you've stopped gets off (the bike goes on its stand), or puts it back if you're at a station with a free slot. Hit a wall hard and you come off.

### Combat test

- **Gangsters** spot you by line of sight, keep their distance, strafe and fire bursts. Headshots do double damage. They drop ammo.
- **The yurei**, a vengeful ghost in a white burial kimono, floats through walls and flickers in and out of phase. Bullets only hit her while she is solid; hurt her badly and she slips away to flank you. Her touch chills you, and from range she throws the soul flames (hitodama) that circle her.
- Health comes back on its own once you are out of combat (5 seconds without taking damage, firing, or an enemy fighting you). Ammo boxes sit by the crossing; there are no health packs. Enemies come back 12 seconds after they die, and everything resets when you respawn.

## Tech

- **Engine:** [Godot 4.5](https://godotengine.org/) with GDScript
- **Renderer:** Compatibility (WebGL 2), so the same project runs in browsers and on desktop
- **Targets:** web first (GitHub Pages), then PC on Steam, maybe mobile later

The web export is single-threaded (thread support off), because GitHub Pages can't send the COOP/COEP headers that threaded builds need.

## Project layout

```
project.godot        Project settings (480x270 internal resolution, nearest filtering)
scenes/main.tscn     Entry scene
scripts/main.gd      Builds the test city: streets, sidewalks, tenements, trees, parked cars
scripts/world/       Sun, sky and fog (sky_light.gd); city prop placement helpers (env_props.gd)
scripts/player.gd    Player controller, camera, aiming, shooting, health
scripts/actors/      Enemies (enemy.gd base, gangster.gd, yurei.gd), shared humanoid body, arm aiming
scripts/combat/      Weapon stats, pickups, effects, synthesised sound effects, physics layers
scripts/ui/          Retro HUD, pause menu, saved settings, and the 3x5 pixel font
shaders/psx.gdshader Retro surface shader with vertex snapping
shaders/psx_textured.gdshader  Same look with a nearest-filtered texture (characters)
shaders/ghost.gdshader         Dithered see-through glow for paranormal enemies
shaders/psx_env.gdshader       City props: atlas with cut-out holes or a per-instance paint colour
shaders/sky.gdshader           Overcast sky that melts into the fog, with a hazy sun glow
models/hero/         Protagonist: hero.glb (rig + idle/walk/run/jump/car in, out and sit), its atlas, and gangster_atlas.png
tools/hero/          Python scripts that generate the protagonist (see below)
models/env/          City props: plants.glb, car.glb, building.glb and their texture atlases
models/spirits/      Spirit enemies: yurei.glb (no skeleton, parts animated in code) and its atlas
tools/env/           Python scripts that paint the prop atlases and build the props in Blender
tools/spirits/       Python scripts for the spirit enemies (yurei atlas + model, concept blockouts)
export_presets.cfg   Web export preset
.github/workflows/   CI: web build to Pages on every merge; itch.io publish on demand
```

## Running locally

1. Install [Godot 4.5](https://godotengine.org/download) (standard build, not .NET).
2. Open Godot, click **Import**, and select this folder's `project.godot`.
3. Press **F5** to play.

## Deploying

Every push to `main` runs `.github/workflows/deploy-web.yml`, which exports the Web preset with Godot in headless mode and publishes it to GitHub Pages. In the repository settings, **Pages > Source** must be set to **GitHub Actions**.

### Publishing on itch.io

GitHub Pages keeps the daily builds. The itch.io page only changes when you choose to publish, with `.github/workflows/publish-itch.yml`:

- **Actions > Publish to itch.io > Run workflow** (optionally type a version, e.g. `0.1.0`), or
- push a tag starting with `v`, e.g. `git tag v0.1.0 && git push origin v0.1.0`.

It exports the same single-threaded Web build (slim engine) and uploads it with [butler](https://itch.io/docs/butler/) to `<ITCH_USER>/fogtown`, channel `html5`. Tick **Threaded build** only together with itch's *SharedArrayBuffer support* option; threaded builds don't run on iPhone/iPad or in Safari.

One-time setup:

1. On itch.io, create a project with the URL `fogtown` and **Kind of project: HTML** (save it as a draft).
2. Copy an API key from **itch.io > Settings > API keys** into a repository secret named `BUTLER_API_KEY` (**Settings > Secrets and variables > Actions > Secrets**).
3. Add a repository variable named `ITCH_USER` with your itch.io username (**Settings > Secrets and variables > Actions > Variables**).
4. Run the workflow once, then on the itch project's edit page tick **This file will be played in the browser** on the `html5` upload.

### Windows build

`.github/workflows/build-windows.yml` exports the **Windows Desktop** preset into one file, `Fogtown.exe` (game data embedded, 64-bit, ~100 MB, no installer):

- every push to `main` and **Actions > Build Windows > Run workflow**: download the zip from the run page, under **Artifacts** (kept 30 days);
- a tag starting with `v` (e.g. `v0.1.0`): also a **GitHub Release** with `Fogtown-windows-v0.1.0.zip`, and the itch.io channel `windows` when the itch secret and variable above exist. Ticking **Also publish to itch.io** on a manual run does the same itch push. On the itch edit page, mark that upload as **Windows**.

The exe isn't code-signed, so Windows SmartScreen shows "Windows protected your PC" the first time: **More info > Run anyway**. On desktop the pause menu has **QUIT GAME** (it saves first). Steam will want the same export, uploaded as a depot with SteamPipe.

## Rebuilding the protagonist

The protagonist is generated from code, not hand-modelled, so tweaks are edits to numbers:

- `tools/hero/palette.py`: the colours (skin, hair, beard, jacket, jeans and so on)
- `tools/hero/make_atlas.py`: paints the 128x128 texture (face, hair, colour swatches). Needs Pillow.
- `tools/hero/build_hero.py`: builds the mesh, rig and animations in Blender and exports `models/hero/hero.glb`

```
python3 tools/hero/make_atlas.py models/hero/hero_atlas.png
blender -b -P tools/hero/build_hero.py -- .        # or: python build_hero.py . with the bpy module
```

NPC outfits reuse the same mesh with a recoloured atlas: `python3 tools/hero/make_atlas.py models/hero/gangster_atlas.png gangster` (colours in `VARIANTS` in `palette.py`).

Add `--render <dir>` to `build_hero.py` to also render turnaround images for a reference sheet.

## Rebuilding the city props

The trees, plants, parked car and tenement are generated from code, like the protagonist:

```
python3 tools/env/make_textures.py .     # paints models/env/*_atlas.png (needs Pillow)
python3 tools/env/build_plants.py .      # Blender Python (bpy): models/env/plants.glb
python3 tools/env/build_car.py .         # models/env/car.glb
python3 tools/env/build_building.py .    # models/env/building.glb
python3 tools/env/build_bike.py .        # models/env/bike.glb (shared bike + docking station)
python3 tools/env/make_ground.py .       # models/env/ground/*.png (roads, lots, bike lane...)
```

The car and building atlases use alpha as a paint mask (alpha 0 = recoloured per instance), so their `.import` files keep `fix_alpha_border` off.
