"""Atlas layouts shared by make_textures.py (painting) and the Blender builders (UVs).

Every tile is (x, y, w, h) in pixels, top-left origin, like an image editor.
Alpha in the atlases means one of two things, depending on the shader setting
on the Godot side (see scripts/world/env_props.gd):
  * cutout tiles (leaf cards, weeds, fire escape): alpha 0 = hole
  * paint-mask atlases (car, building): alpha 0 = "body colour" pixels that the
    per-instance tint recolours, alpha 255 = fixed colour (glass, chrome, trim)
"""

PLANTS_SIZE = 128
PLANTS = {
    "bark":       (0, 0, 32, 64),
    "bark_dead":  (32, 0, 32, 64),
    "leaf_blob":  (64, 0, 64, 64),   # opaque leafy mass for canopy lumps
    "leaf_card":  (0, 64, 64, 64),   # cut-out leaf cluster for ragged edges
    "pine":       (64, 64, 32, 32),
    "weed_card":  (96, 64, 32, 32),  # cut-out grass/weed tuft
    "concrete":   (64, 96, 32, 32),
    "soil":       (96, 96, 16, 16),
    "grate":      (112, 96, 16, 16),
    "pot":        (96, 112, 32, 16),
}

CAR_SIZE = 128
CAR = {
    "side":    (0, 0, 128, 32),    # whole side elevation, front of the car at the left
    "glass_s": (0, 32, 64, 16),    # side windows (pillars painted in body colour)
    "glass_f": (64, 32, 32, 16),   # windscreen
    "glass_r": (96, 32, 32, 16),   # rear window
    "front":   (0, 48, 64, 24),    # grille, headlights, bumper
    "rear":    (64, 48, 64, 24),   # tail lights, bumper, plate
    "paint":   (0, 72, 32, 32),    # bonnet/roof/boot panels
    "tyre":    (32, 72, 32, 32),   # wheel face: tyre ring + hubcap
    "tread":   (64, 72, 16, 32),
    "under":   (80, 72, 16, 16),
    "chrome":  (96, 72, 16, 16),
    "bumper":  (80, 88, 32, 16),
    # interior, seen through an open door
    "carpet":  (112, 72, 16, 16),
    "steering": (112, 88, 16, 16),  # wheel rim + hub, cut to an octagon
    "seat":    (0, 104, 32, 24),    # vinyl bench: piping and tufts
    "dash":    (32, 104, 32, 24),   # dials, radio, glovebox
    "door_in": (64, 104, 48, 24),   # door card: armrest, handle, window crank
    "cabin":   (112, 104, 16, 24),  # headliner / side walls
}

# The sports convertible (tools/env/build_sports.py, paint_sports.py): same
# layout idea as the saloon, plus the cockpit trim and the folded soft top.
SPORTS_SIZE = 128
SPORTS = {
    "side":    (0, 0, 128, 32),    # side elevation, front at the left: 4.3 m x 0.2..1.0 m
    "rim":     (0, 32, 32, 16),    # padded leather roll round the cockpit edge
    "deck":    (32, 32, 32, 16),   # rear deck behind the cockpit, body colour
    "glass_f": (64, 32, 32, 16),   # windscreen in its chrome frame
    "hood":    (96, 32, 32, 16),   # folded black canvas top
    "front":   (0, 48, 64, 24),    # oval grille, round lamps, slim bumper
    "rear":    (64, 48, 64, 24),   # round tail lamps, plate, bumper
    "paint":   (0, 72, 32, 32),    # bonnet / deck panels
    "tyre":    (32, 72, 32, 32),   # wire wheel + whitewall-free tyre
    "tread":   (64, 72, 16, 32),
    "under":   (80, 72, 16, 16),
    "chrome":  (96, 72, 16, 16),
    "bumper":  (80, 88, 32, 16),
    "carpet":  (112, 72, 16, 16),
    "steering": (112, 88, 16, 16), # wood rim, three chrome spokes
    "seat":    (0, 104, 32, 24),   # ox-blood leather bucket seat
    "dash":    (32, 104, 32, 24),  # walnut dash, row of round dials
    "door_in": (64, 104, 48, 24),  # door card: leather, pocket, chrome pull
    "cabin":   (112, 104, 16, 24), # cockpit side walls / bulkhead (leather)
}

# The supercar store's three cars (tools/env/build_supercars.py,
# paint_supercars.py): the saloon's tile set at twice the resolution, one
# atlas per car (hyper_atlas.png, aero_atlas.png, gt_atlas.png).
SUPER_SIZE = 256
SUPER = {
    "side":    (0, 0, 256, 64),     # side elevation, front at the left, z 0.2 .. 1.0 m
    "glass_s": (0, 64, 128, 32),    # side windows
    "glass_f": (128, 64, 64, 32),   # windscreen
    "glass_r": (192, 64, 64, 32),   # rear window / glass roof
    "front":   (0, 96, 128, 48),    # lamps, intakes, splitter
    "rear":    (128, 96, 128, 48),  # light bar, diffuser, exhausts
    "paint":   (0, 144, 64, 64),    # bonnet / roof / deck panels
    "tyre":    (64, 144, 64, 64),   # alloy wheel face + tyre
    "tread":   (128, 144, 32, 64),
    "under":   (160, 144, 32, 32),  # black: underside, trim
    "chrome":  (192, 144, 32, 32),  # dark satin trim (mirrors, wing posts)
    "bumper":  (160, 176, 64, 32),  # gloss black lower trim
    "carpet":  (224, 144, 32, 32),
    "steering": (224, 176, 32, 32),
    "seat":    (0, 208, 64, 48),
    "dash":    (64, 208, 64, 48),
    "door_in": (128, 208, 96, 48),
    "cabin":   (224, 208, 32, 48),
}

BUILDING_SIZE = 256
BUILDING = {
    "win":        (0, 0, 64, 64),     # brick bay with a sash window
    "win_lit":    (64, 0, 64, 64),    # same, warm light behind a drawn blind
    "win_shade":  (128, 0, 64, 64),   # blind half down
    "brick":      (192, 0, 64, 64),   # plain brick bay
    "shop":       (0, 64, 64, 64),    # shop window, sign band above
    "shop_door":  (64, 64, 64, 64),   # glazed shop door with transom
    "entry":      (128, 64, 64, 64),  # tenement front door with stoop
    "side_low":   (192, 64, 64, 64),  # ground-floor side wall: brick, small barred window
    "cornice":    (0, 128, 64, 16),
    "belt":       (64, 128, 64, 16),  # stone band between shop and flats
    "plinth":     (128, 128, 64, 16),
    "cap":        (192, 128, 64, 16), # parapet coping stone
    "awning":     (0, 144, 64, 32),
    "sign":       (64, 144, 64, 32),  # shop sign letters
    "tank":       (128, 144, 32, 32), # water tower staves
    "tank_roof":  (160, 144, 32, 32),
    "roof":       (192, 144, 64, 64), # tar and gravel
    "escape":     (0, 176, 64, 64),   # fire-escape railing (cut-out)
    "steel":      (64, 176, 16, 16),
    "roof_door":  (80, 176, 32, 32),
    "duct":       (112, 176, 16, 16),
}


def uv_rect(table, size, name):
    """Tile -> (u0, v0, u1, v1) in Blender UV space (origin bottom-left)."""
    x, y, w, h = table[name]
    return (x / size, 1 - (y + h) / size, (x + w) / size, 1 - y / size)

# Residential apartment block (stucco walls are paint-masked like the brick).
RESIDENTIAL_SIZE = 256
RESIDENTIAL = {
    "win":           (0, 0, 64, 64),     # stucco bay with a sliding aluminium window
    "win_lit":       (64, 0, 64, 64),
    "win_shutter":   (128, 0, 64, 64),   # roller shutter half down
    "plain":         (192, 0, 64, 64),
    "balc_door":     (0, 64, 64, 64),    # glass sliding door onto a balcony
    "balc_door_lit": (64, 64, 64, 64),
    "lobby":         (128, 64, 64, 64),  # glazed lobby door, steel canopy, street number
    "ground_win":    (192, 64, 64, 64),  # granite cladding with a barred window
    "rail":          (0, 128, 64, 32),   # balcony railing (cut-out)
    "slab":          (64, 128, 64, 16),  # balcony slab edge
    "band":          (64, 144, 64, 16),  # floor band
    "cladding":      (128, 128, 64, 32), # dark granite plinth
    "ac":            (192, 128, 32, 32), # air conditioner front
    "ac_side":       (224, 128, 32, 32),
    "roof":          (0, 160, 64, 64),
    "slab_under":    (64, 160, 64, 64),
    "hut":           (128, 160, 64, 64), # rooftop stair hut with a steel door
    "steel":         (192, 160, 16, 16),
    "cap":           (208, 160, 48, 16),
}

# Deli interior (walk-in shop on the ground floor of one tenement).
DELI_SIZE = 128
DELI = {
    "floor":       (0, 0, 32, 32),      # black and white tiles
    "wall":        (32, 0, 32, 32),     # cream plaster
    "wainscot":    (64, 0, 32, 16),     # green glazed tiles, lower wall
    "trim":        (64, 16, 32, 16),    # dark wood rail
    "ceiling":     (96, 0, 32, 32),     # pressed tin
    "counter":     (0, 32, 64, 32),     # wood front with a glass pastry case
    "counter_top": (64, 32, 32, 16),    # marble
    "wood":        (96, 32, 32, 32),
    "shelf":       (0, 64, 64, 32),     # shelves with jars, cans and bread
    "menu":        (64, 64, 64, 32),    # chalk menu board
    "coffee":      (0, 96, 32, 32),     # espresso machine front
    "cooler":      (32, 96, 32, 32),    # drinks fridge
    "table":       (64, 96, 16, 16),
    "chrome":      (80, 96, 16, 16),
    "vinyl":       (96, 96, 16, 16),    # red stool seat
    "lamp":        (112, 96, 16, 16),   # glowing lampshade
    "frame":       (64, 112, 16, 16),   # dark green shop-front frame
    "window_in":   (80, 112, 48, 16),   # foggy street seen through the glass
}

# Player's starter apartment (first floor of the home apartment block).
APARTMENT_SIZE = 128
APARTMENT = {
    "floor_wood":  (0, 0, 32, 32),      # worn floorboards, main room
    "floor_stone": (32, 0, 32, 32),     # big pale stone tiles, kitchen
    "ceiling":     (80, 0, 16, 16),     # flat plaster
    "wall":        (96, 0, 32, 32),     # faded green-grey plaster
    "skirting":    (80, 16, 16, 8),     # dark skirting board
    "frame":       (80, 24, 16, 8),     # off-white painted wood (windows, doors)
    "door":        (0, 32, 16, 32),     # front door: panels, peephole, chain
    "door_bath":   (16, 32, 16, 32),    # plain bathroom door
    "cabinet":     (32, 32, 32, 16),    # white handleless kitchen front, grip channel
    "counter_top": (32, 48, 16, 16),    # white quartz
    "hob":         (48, 48, 16, 16),    # black glass induction hob
    "counter_edge": (64, 48, 16, 16),   # grey worktop edge
    "oven":        (64, 32, 16, 16),    # built-in oven, black glass
    "steel":       (112, 32, 16, 16),
    "sink":        (96, 48, 16, 16),    # steel basin seen from above
    "porcelain":   (112, 48, 16, 16),
    "box_side":    (0, 64, 32, 32),     # cardboard, packing tape, marker scrawl
    "box_top":     (32, 64, 32, 32),    # flaps taped shut
    "mirror":      (64, 64, 16, 16),
    "shower_floor": (80, 64, 16, 16),   # small white hex mosaic with a drain
    "radiator":    (64, 80, 16, 16),
    "frame_black": (80, 80, 16, 16),    # black window frame (kitchen)
    "lamp":        (0, 96, 16, 16),     # bare glowing bulb
    "sill":        (16, 96, 16, 8),     # stone window sill
    "dark":        (16, 104, 16, 8),    # handles, cord, rubber
    "marble":      (32, 96, 32, 32),    # white marble slab walls, kitchen
    "downlight":   (0, 112, 16, 16),    # recessed ceiling light
    "sink_black":  (16, 112, 16, 16),   # black undermount sink
    "terrazzo":    (64, 96, 32, 32),    # big hex terrazzo tiles, bathroom floor
    "teal_tile":   (96, 96, 16, 32),    # glazed teal tiles stacked vertically (shower)
    "chevron":     (112, 96, 16, 32),   # white wallpaper with black chevron dashes
    "walnut":      (80, 32, 16, 32),    # walnut vanity front with a black bar handle
    "brass":       (96, 32, 16, 16),    # brushed brass (taps, mirror rim, sconce)
    # bed and nightstand
    "oak":         (64, 0, 16, 32),     # light oak, straight grain (bed frame, headboard)
    "duvet":       (96, 64, 16, 32),    # slate blue washed-linen duvet, soft creases
    "linen":       (112, 64, 16, 16),   # off-white linen (pillows, turned-down sheet)
    "mattress":    (112, 80, 16, 16),   # mattress side: white ticking, piped seam
}

# Harbor district, batch 1 (the docks): warehouses, gatehouse, flood wall,
# portal crane, old power station + chimney. 16 px per metre on the facades.
# Plaster tiles are paint masks (alpha 0 = tinted per warehouse); brick,
# steel, glass and stone are fixed colours.
HARBOR_SIZE = 512
HARBOR = {
    # 4 m x 8 m facade bays
    "wh_door":     (0, 0, 64, 128),    # warehouse: roller door + transom, pilasters
    "wh_win":      (64, 0, 64, 128),   # warehouse: tall arched window
    "wh_plain":    (128, 0, 64, 128),
    "wh_end":      (192, 0, 64, 128),  # warehouse end: arched double door
    "gh_win":      (256, 0, 64, 128),  # gatehouse: rusticated ground floor, pedimented window above
    "gh_plain":    (320, 0, 64, 128),
    "ps_win":      (384, 0, 64, 128),  # power station: brick, tall arched steel window
    "ps_door":     (448, 0, 64, 128),  # power station: brick, big steel door
    # bands, roofs, details
    "wh_parapet":  (0, 128, 128, 32),  # 8 m x 2 m cornice + parapet panels
    "wh_roof":     (128, 128, 64, 64), # corrugated sheet, 4 x 4 m
    "gh_pass":     (192, 128, 64, 64), # rusticated plaster inside the gate arch
    "clock":       (256, 128, 64, 64),
    "gh_roof":     (320, 128, 32, 32), # zinc / green copper
    "glass":       (352, 160, 32, 32),
    "gh_cornice":  (352, 128, 64, 16),
    "stone":       (352, 144, 64, 16),
    "ps_cornice":  (416, 128, 64, 16), # corbelled brick band
    "ps_roof":     (416, 144, 32, 32),
    "brick":       (448, 128, 64, 64), # chimney brick with a dark band
    "num_1":       (0, 160, 32, 32),   # enamel warehouse number plates
    "num_2":       (32, 160, 32, 32),
    "num_3":       (64, 160, 32, 32),
    "num_4":       (96, 160, 32, 32),
    "soot":        (384, 176, 32, 16), # chimney top, blackened
    # flood wall (4 m x 3 m) and gate
    "wall":        (0, 192, 64, 48),
    "wall_graf_a": (64, 192, 64, 48),
    "wall_graf_b": (128, 192, 64, 48),
    "wall_top":    (192, 192, 64, 16),
    "gate":        (256, 192, 64, 48), # sliding steel gate, hazard stripe
    # crane
    "crane_paint": (320, 192, 32, 32), # worn yellow
    "crane_rust":  (352, 192, 32, 32),
    "crane_cab":   (384, 192, 64, 32), # cabin side with windows
    "crane_dark":  (448, 192, 32, 32), # machinery, black grease
    "crane_truss": (384, 224, 64, 32), # jib side: lattice painted on
    "wheel":       (480, 192, 32, 32),
}

# Harbor batch 2 (river + old town), in the empty lower half of the same atlas.
HARBOR.update({
    "mk_arch":     (0, 256, 64, 128),   # market: shop arch below, balcony window above
    "mk_door":     (64, 256, 64, 128),  # market: entrance bay (the arch is cut in the mesh)
    "mk_tower":    (128, 256, 64, 128), # market corner tower: quoins, tall window, oculus
    "ch_tower":    (192, 256, 64, 128), # church tower: small window, belfry arch
    "ch_front":    (256, 256, 128, 128),# church front, 8 x 8 m: portal + rose window
    "hull":        (384, 256, 64, 64),  # freighter side: rust red, waterline, black bottom
    "hatch":       (448, 256, 64, 64),
    "deck":        (384, 320, 64, 64),
    "bridge_win":  (448, 320, 64, 32),
    "bridge_wall": (448, 352, 64, 32),
    "col_shop":    (0, 384, 64, 64),    # colonial house ground floor, 4 x 4 m bays
    "col_win":     (64, 384, 64, 64),   # upper floor: french window, shutters, iron balcony
    "col_azulejo": (128, 384, 64, 64),  # blue-and-white tiled front, fixed colour
    "col_shop_b":  (192, 384, 64, 64),
    "tile_roof":   (256, 384, 64, 64),  # terracotta barrel tiles
    "mk_inner":    (320, 384, 64, 64),  # courtyard food stall front
    "funnel":      (384, 384, 32, 64),
    "ferry_side":  (416, 384, 64, 32),
    "ferry_top":   (416, 416, 32, 32),
    "planks":      (448, 416, 32, 32),
    "pile":        (480, 416, 16, 32),
    "col_cornice": (0, 448, 64, 16),
    "mansard":     (64, 448, 32, 32),
    "police":      (96, 448, 64, 16),
    "sign_market": (96, 464, 64, 16),
    "azulejo_cap": (160, 448, 32, 32),  # tiled tower cap
})

# Gas station kit (pumps, island, canopy, price sign, cashier booth).
GAS_SIZE = 256
GAS = {
    "pump_front":   (0, 0, 32, 80),     # 0.62 x 1.55 m dispenser face: dials, hose plate
    "pump_side":    (32, 0, 24, 80),
    "pump_sign":    (56, 0, 40, 16),    # lit "GAS" box on top of the pump
    "sign_end":     (96, 0, 16, 16),
    "metal":        (112, 0, 16, 16),
    "hose":         (128, 0, 8, 16),
    "nozzle":       (136, 0, 16, 16),   # holster with the nozzle hung in it
    "board":        (160, 0, 64, 48),   # pole sign, 2.4 x 1.8 m: GAS + price
    "pole":         (224, 0, 16, 32),
    "red":          (240, 0, 16, 16),
    "concrete":     (0, 80, 32, 32),
    "hazard":       (32, 80, 32, 16),   # yellow and black stripes
    "fascia":       (64, 80, 128, 16),  # canopy edge, white with a red band
    "fascia_text":  (64, 96, 128, 16),  # same with GAS  SERVICE
    "canopy_under": (192, 80, 64, 64),  # light panels, 4 x 4 m
    "column":       (0, 112, 16, 64),
    "roof":         (16, 112, 32, 32),
    "kiosk_win":    (64, 112, 32, 64),  # booth: cashier window, 1.6 x 3 m
    "kiosk_door":   (96, 112, 32, 64),
    "kiosk_side":   (128, 112, 64, 64), # 2.8 x 3 m, small window, REPAIRS sign
    "kiosk_roof":   (192, 144, 32, 32),
    "kiosk_trim":   (16, 144, 48, 16),
}

# Harbor neighbours' props (tools/env/build_neighbors.py): Rita's boteco
# kiosk, benches, bar stools, plastic tables, Tanaka's rod and fish cooler,
# Celeste's shopping trolley and thermos, Biel's bike, Valdir's cane.
NEIGHBORS_SIZE = 128
NEIGHBORS = {
    "kiosk_front": (0, 0, 64, 32),      # 2 m x 1 m counter front: painted planks
    "sign":        (64, 0, 64, 16),     # BAR DA RITA board
    "awning":      (64, 16, 64, 16),    # striped canvas, scalloped edge
    "shutter":     (0, 32, 32, 32),     # corrugated roll-down door
    "shelves":     (32, 32, 32, 32),    # bottles and tins on shelves
    "kiosk_wall":  (64, 32, 32, 32),    # painted sheet metal
    "zinc":        (96, 32, 32, 16),    # counter top
    "crate":       (96, 48, 32, 16),    # beer crate side, bottle necks on top
    "bench_wood":  (0, 64, 32, 16),     # green painted slats
    "trolley":     (32, 64, 32, 16),    # tartan shopping trolley bag
    "iron":        (64, 64, 16, 16),    # dark green cast iron
    "concrete":    (80, 64, 16, 16),
    "bike":        (96, 64, 16, 16),    # black frame paint, chipped
    "chrome":      (112, 64, 16, 16),
    "rubber":      (0, 80, 16, 16),     # tyre
    "plastic_red": (16, 80, 16, 16),    # bar table and chairs
    "plastic_wht": (32, 80, 16, 16),
    "thermos":     (48, 80, 16, 16),    # red thermos
    "rod":         (64, 80, 16, 16),    # dark fibreglass with thread wraps
    "cork":        (80, 80, 16, 16),
    "bucket":      (96, 80, 16, 16),    # blue plastic
    "canvas":      (112, 80, 16, 16),   # folding stool seat
    "cane":        (0, 96, 16, 16),     # dark wood
    "bottle":      (16, 96, 16, 16),    # brown glass with a label
    "fish":        (32, 96, 16, 16),
    "bollard":     (48, 96, 16, 16),    # black iron
    "rust":        (64, 96, 16, 16),
    "crate_or":    (80, 96, 16, 16),    # orange plastic crate on the bike rack
    "cooler":      (96, 96, 16, 16),    # white polystyrene box
    "saddle":      (112, 96, 16, 16),   # brown leather
    "table_top":   (0, 112, 32, 16),
    "floor":       (32, 112, 32, 16),   # kiosk floor boards
}

# Shared city bike + docking station kit (tools/env/build_bike.py, paint_bike.py).
# Frame, fenders and dock posts use the paint mask (alpha 0 = scheme colour);
# wheels, chainring and basket go on the cut-out material (alpha 0 = hole).
BIKE_SIZE = 128
BIKE = {
    "paint":     (0, 0, 16, 16),     # frame tube enamel (paint mask, soft highlight)
    "steel":     (16, 0, 16, 16),    # bars, stem, seatpost, rack, spokes hub
    "black":     (32, 0, 16, 16),    # grips, pedals, kickstand foot
    "saddle":    (48, 0, 16, 16),    # sprung saddle top, black-brown leather
    "tyre":      (64, 0, 16, 16),    # black rubber, side wall
    "tread":     (80, 0, 16, 16),
    "guard":     (96, 0, 32, 16),    # chain guard: dark plate with a stripe (paint) and the fleet number
    "spokes":    (0, 16, 64, 64),    # CUT-OUT wheel face: rim, 28 spokes, hub
    "chainring": (64, 16, 32, 32),   # CUT-OUT chainring with lightening holes
    "basket":    (96, 16, 32, 32),   # CUT-OUT black wire mesh
    "lamp":      (64, 48, 16, 16),   # front lamp lens
    "reflector": (80, 48, 16, 16),   # red rear reflector
    "chain":     (96, 48, 32, 8),
    "post":      (0, 80, 16, 48),    # dock bollard face: lock jaw, LEDs, number plate (0.25 x 0.95 m)
    "post_side": (16, 80, 16, 48),
    "totem":     (32, 80, 32, 48),   # station totem front: header with bike pictogram, map, screen
    "totem_side": (64, 80, 16, 48),
    "concrete":  (80, 64, 16, 16),
    "led_green": (96, 56, 8, 8),
    "led_red":   (104, 56, 8, 8),
    "rubber_strip": (112, 56, 16, 8),  # the black wheel channel set in the plinth
    "plinth":    (80, 80, 48, 16),   # concrete plinth top with the wheel channel
    "header":    (80, 96, 48, 16),   # totem roof sign: pictogram + BIKES
    "dark":      (80, 112, 16, 16),
}

# Clothes store interior (walk-in shop on the ground floor of one tenement,
# same shell as the deli). Displayed garments use the hero atlas instead (see
# tools/env/build_clothes.py), so they show exactly what you'll wear.
CLOTHES_SIZE = 128
CLOTHES = {
    "floor":       (0, 0, 32, 32),      # oiled oak boards
    "wall":        (32, 0, 32, 32),     # warm grey plaster
    "wainscot":    (64, 0, 32, 16),     # dark green painted panelling
    "trim":        (64, 16, 32, 16),    # walnut dado rail
    "ceiling":     (96, 0, 32, 32),     # white plaster with a cornice line
    "counter":     (0, 32, 64, 32),     # walnut counter front, two panels
    "counter_top": (64, 32, 32, 16),    # glass-topped counter
    "register":    (64, 48, 32, 16),    # brass cash register front
    "wood":        (96, 32, 32, 32),    # walnut
    "stock":       (0, 64, 64, 32),     # shelves of folded shirts and sweaters
    "mirror":      (64, 64, 32, 32),    # tall mirror, foggy silver
    "curtain":     (96, 64, 32, 32),    # fitting room curtain, heavy red velvet
    "sign":        (0, 96, 64, 16),     # CLOTHING, cream letters on bottle green
    "chrome":      (64, 96, 16, 16),
    "plinth":      (80, 96, 16, 16),    # mannequin stand, black
    "lamp":        (96, 96, 16, 16),    # glowing lampshade
    "frame":       (112, 96, 16, 16),   # bottle-green shop-front frame
    "window_in":   (0, 112, 48, 16),    # foggy street seen through the glass
    "shoebox":     (48, 112, 16, 16),   # stacked shoe boxes
    "pouf":        (64, 112, 16, 16),   # tan leather fitting stool
    "rug":         (80, 112, 32, 16),   # worn runner
    "steel":       (112, 112, 16, 16),
}

# Gang hideouts (hideout 1: Bar Gaivota, a harbor bar with the gang's back
# room in the cellar). One shared atlas for shells, furniture and clutter,
# painted by tools/env/paint_hideout.py; geometry tools/env/build_hideout.py.
HIDEOUT_SIZE = 256
HIDEOUT = {
    # row 0: walls and floors
    "ext":        (0, 0, 32, 32),      # faded ochre plaster, outside
    "ext_base":   (32, 0, 32, 32),     # grey stone plinth, outside
    "boards":     (64, 0, 32, 32),     # dark bar floorboards
    "checker":    (96, 0, 32, 32),     # black and white kitchen / WC tiles
    "concrete":   (128, 0, 32, 32),    # stained cellar concrete
    "plaster":    (160, 0, 32, 32),    # nicotine-yellow inside plaster
    "wainscot":   (192, 0, 32, 16),    # dark varnished panelling
    "trim":       (192, 16, 32, 16),   # dado rail
    "ceiling":    (224, 0, 32, 32),    # smoke-stained ceiling
    # row 1
    "brick":      (0, 32, 32, 32),     # old cellar brick, whitewash flaking
    "bar_front":  (32, 32, 64, 32),    # bar counter front: panels + brass foot rail
    "bottles":    (96, 32, 64, 32),    # back-bar shelves of bottles
    "mirror":     (160, 32, 32, 32),   # foggy back-bar mirror
    "door_wood":  (192, 32, 32, 64),   # old panelled door
    "door_metal": (224, 32, 32, 64),   # grey steel back door
    # row 2
    "window":     (0, 64, 32, 32),     # bar window, lit amber glass and mullions
    "shutter":    (32, 64, 32, 32),    # closed green shutters (upper floor)
    "sign":       (64, 64, 96, 16),    # BAR GAIVOTA
    "awning":     (64, 80, 96, 16),    # faded red-and-cream awning stripes
    "jukebox":    (160, 64, 32, 32),
    # row 3
    "pinball":    (0, 96, 32, 32),
    "slot":       (32, 96, 32, 32),    # slot machine front
    "felt":       (64, 96, 32, 32),    # green baize
    "crate":      (96, 96, 32, 32),    # wooden crate slats
    "carton":     (128, 96, 32, 32),   # cardboard cartons, taped
    "keg":        (160, 96, 32, 32),   # steel keg / gas bottle bands
    "metal":      (192, 96, 32, 32),   # grey painted steel
    "dark":       (224, 96, 32, 32),   # near-black (TV backs, coal shade, gaps)
    # row 4: wall clutter
    "poster_a":   (0, 128, 32, 32),    # football team poster
    "poster_b":   (32, 128, 32, 32),   # beer advert, girl in a swimsuit (old ad)
    "calendar":   (64, 128, 32, 32),
    "pennants":   (96, 128, 64, 16),   # club pennants on a string
    "dartboard":  (96, 144, 16, 16),
    "clock":      (112, 144, 16, 16),
    "citymap":    (128, 144, 32, 16),  # city map with pins
    "tv":         (160, 128, 32, 32),  # CRT showing a football match
    "radio":      (192, 128, 32, 16),
    "news":       (192, 144, 32, 16),  # newspaper stack
    "photo":      (224, 128, 32, 32),  # framed team photo
    # row 5: kitchen, WC, soft things
    "stove":      (0, 160, 32, 32),
    "fridge":     (32, 160, 32, 32),
    "sink":       (64, 160, 32, 16),
    "steel":      (64, 176, 32, 16),
    "porcelain":  (96, 160, 32, 32),
    "wtile":      (128, 160, 32, 32),  # white wall tiles
    "fabric":     (160, 160, 32, 32),  # worn red sofa fabric
    "mattress":   (192, 160, 32, 32),  # stained ticking
    "leather":    (224, 160, 32, 32),  # brown leather
    # row 6: the gang's things
    "cash":       (0, 192, 32, 32),    # bundles of notes
    "safe":       (32, 192, 32, 32),
    "counter_mc": (64, 192, 32, 32),   # money counting machine front
    "gunrack":    (96, 192, 32, 32),   # pegboard behind the rack
    "wine":       (128, 192, 32, 32),  # dusty wine rack, bottle ends
    "boiler":     (160, 192, 32, 32),
    "coal":       (192, 192, 32, 32),
    "ammo":       (224, 192, 32, 32),  # olive ammo box with stencil
    # row 7: small bits
    "ledger":     (0, 224, 16, 16),
    "papers":     (16, 224, 16, 16),
    "lamp":       (32, 224, 16, 16),   # glowing shade / bulb
    "brass":      (48, 224, 16, 16),
    "rug":        (64, 224, 32, 32),
    "wood":       (96, 224, 32, 32),   # table wood
    "chrome":     (128, 224, 32, 32),
    "fusebox":    (160, 224, 32, 32),
    "bell":       (192, 224, 16, 16),  # red alarm bell
    "phonebox":   (208, 224, 16, 16),  # grey telephone junction box
    "chain":      (224, 224, 32, 32),  # chain-link (drawn on a dark cage frame)
    "red":        (192, 240, 16, 16),
    "cream":      (208, 240, 16, 16),
}

# Hideout 5: Edifício Aurora, a 60s downtown block taken over by the gang
# (tools/env/build_aurora.py, painted by tools/env/paint_aurora.py). Tiles
# marked "copy" are taken as they are from the HIDEOUT atlas.
AURORA_SIZE = 256
AURORA = {
    # row 0: walls and floors
    "ext":        (0, 0, 32, 32),      # faded blue-grey pastilha mosaic, outside
    "ext_base":   (32, 0, 32, 32),     # dark granite plinth
    "lobby":      (64, 0, 32, 32),     # worn terrazzo, cracked
    "boards":     (96, 0, 32, 32),     # copy
    "checker":    (128, 0, 32, 32),    # copy
    "concrete":   (160, 0, 32, 32),    # copy
    "plaster":    (192, 0, 32, 32),    # copy
    "ceiling":    (224, 0, 32, 32),    # copy
    # row 1
    "brick":      (0, 32, 32, 32),     # copy (courtyard walls)
    "wtile":      (32, 32, 32, 32),    # copy
    "carpet":     (64, 32, 32, 32),    # wine-red carpet, worn paths
    "lino":       (96, 32, 32, 32),    # brown-green linoleum
    "roof":       (128, 32, 32, 32),   # tar paper and gravel
    "terrace":    (160, 32, 32, 32),   # terracotta tiles
    "wallpaper":  (192, 32, 32, 32),   # 70s brown and orange wallpaper
    "wainscot":   (224, 32, 32, 16),   # copy
    "trim":       (224, 48, 32, 16),   # copy
    # row 2
    "window":     (0, 64, 32, 32),     # copy (lit)
    "window_dk":  (32, 64, 32, 32),    # unlit window, curtains
    "sign":       (64, 64, 96, 16),    # EDIFICIO AURORA
    "sign_bet":   (64, 80, 96, 16),    # APOSTAS
    "rolldoor":   (160, 64, 32, 32),   # garage roller shutter
    "mailbox":    (192, 64, 32, 32),   # brass mailboxes
    "chalk":      (224, 64, 32, 32),   # chalkboard: today's numbers
    # row 3
    "felt":       (0, 96, 32, 32),     # copy
    "crate":      (32, 96, 32, 32),    # copy
    "carton":     (64, 96, 32, 32),    # copy
    "keg":        (96, 96, 32, 32),    # copy
    "metal":      (128, 96, 32, 32),   # copy
    "dark":       (160, 96, 32, 32),   # copy
    "slot":       (192, 96, 32, 32),   # copy
    "jukebox":    (224, 96, 32, 32),   # copy
    # row 4: wall clutter
    "poster_a":   (0, 128, 32, 32),    # copy
    "poster_b":   (32, 128, 32, 32),   # copy
    "calendar":   (64, 128, 32, 32),   # copy
    "tv":         (96, 128, 32, 32),   # copy
    "radio":      (128, 128, 32, 16),  # copy
    "news":       (128, 144, 32, 16),  # copy
    "citymap":    (160, 128, 32, 16),  # copy
    "scanner":    (160, 144, 32, 16),  # police scanner, green LEDs
    "photo":      (192, 128, 32, 32),  # copy
    "art":        (224, 128, 32, 32),  # loud abstract painting (penthouse)
    # row 5: kitchen, bath, soft things
    "stove":      (0, 160, 32, 32),    # copy
    "fridge":     (32, 160, 32, 32),   # copy
    "sink":       (64, 160, 32, 16),   # copy
    "steel":      (64, 176, 32, 16),   # copy
    "porcelain":  (96, 160, 32, 32),   # copy
    "fabric":     (128, 160, 32, 32),  # copy
    "mattress":   (160, 160, 32, 32),  # copy
    "leather":    (192, 160, 32, 32),  # copy
    "blanket":    (224, 160, 32, 32),  # army-green blanket
    # row 6: the gang's things, cars
    "cash":       (0, 192, 32, 32),    # copy
    "safe":       (32, 192, 32, 32),   # copy
    "ammo":       (64, 192, 32, 32),   # copy
    "water":      (96, 192, 32, 32),   # aquarium / jacuzzi water
    "leaves":     (128, 192, 32, 32),  # potted plants
    "tyre":       (160, 192, 32, 32),
    "car_red":    (192, 192, 32, 32),  # stolen car body
    "van":        (224, 192, 32, 32),  # off-white van body
    # row 7: small bits
    "ledger":     (0, 224, 16, 16),    # copy
    "papers":     (16, 224, 16, 16),   # copy
    "lamp":       (32, 224, 16, 16),   # copy
    "brass":      (48, 224, 16, 16),   # copy
    "bottles":    (0, 240, 32, 16),    # bottle glass (green, amber, clear)
    "pigeon":     (32, 240, 32, 16),   # grey pigeon feathers
    "rug":        (64, 224, 32, 32),   # copy
    "wood":       (96, 224, 32, 32),   # copy
    "chrome":     (128, 224, 32, 32),  # copy
    "gold":       (160, 224, 16, 16),
    "glass":      (176, 224, 16, 16),  # dark car / table glass
    "red":        (160, 240, 16, 16),  # copy
    "cream":      (176, 240, 16, 16),  # copy
    "chain":      (192, 224, 32, 32),  # copy (cutout)
    "fusebox":    (224, 224, 32, 32),  # copy
}
