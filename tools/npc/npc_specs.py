"""The Harbor's neighbourhood NPCs: colours, face and outfit settings.

Each NPC has its own mesh (tools/npc/build_npc.py) and 256 px atlas
(tools/npc/make_npc_atlas.py) on the hero's skeleton and animation set, in the
same atlas layout as the hero (see tools/hero/palette.py). Up to 32 painted
tiles: rows 128-255 of the right half.

`scale` is the uniform scale the game applies to the rig (the skeleton is the
hero's 1.75 m one), so Biel reads as a teenager and Celeste as a short lady.
`patterns` picks how a tile is painted (see make_npc_atlas.py).
"""

NPCS = {
    # --- 1. Seu Kenji Tanaka, the night fisherman -------------------------
    "tanaka": {
        "title": "SEU KENJI TANAKA  (the night fisherman)",
        "scale": 0.95,
        "notes": [
            'Where/when: edge of the quay by the crane, dusk to 2 AM.  Sells fresh fish; fishing minigame; explains the yokai.',
            'Look: thin 70s Japanese-Brazilian, cropped white hair, faded mustard oilskin raincoat with patched elbows,',
            'navy trousers in black rubber boots, khaki bucket hat, white styrofoam cooler on a blue strap.',
            "guesses: coat and hat colours, the cooler on his hip, no beard. His bamboo rod will be a separate prop (like the contractor's clipboard).",
        ],
        "swatches": [
            ("skin",         (0.80, 0.65, 0.50)),
            ("skin_shadow",  (0.64, 0.50, 0.38)),
            ("hair",         (0.72, 0.71, 0.68)),   # cropped white-grey
            ("stubble",      (0.62, 0.58, 0.52)),
            ("coat",         (0.52, 0.46, 0.26)),   # faded mustard oilskin raincoat
            ("coat_light",   (0.60, 0.54, 0.32)),
            ("coat_dark",    (0.36, 0.32, 0.18)),
            ("patch",        (0.30, 0.34, 0.38)),   # blue-grey patches on the elbows
            ("shirt",        (0.42, 0.44, 0.40)),   # grey work shirt at the collar
            ("trousers",     (0.24, 0.26, 0.30)),   # navy work trousers
            ("boot",         (0.12, 0.13, 0.12)),   # black rubber boots
            ("hat",          (0.46, 0.48, 0.38)),   # faded khaki bucket hat
            ("hat_dark",     (0.34, 0.36, 0.28)),
            ("cooler",       (0.88, 0.88, 0.84)),   # white styrofoam cooler
            ("strap",        (0.20, 0.30, 0.42)),   # blue nylon strap
            ("lip",          (0.62, 0.45, 0.38)),
            ("button",       (0.20, 0.18, 0.14)),
            ("lining",       (0.20, 0.24, 0.20)),   # dark green coat lining
        ],
        "patterns": {"coat": "oilskin", "coat_light": "oilskin", "coat_dark": "oilskin",
                     "patch": "cloth", "hair": "strands", "hat": "canvas", "hat_dark": "canvas",
                     "boot": "rubber", "cooler": "foam", "strap": "webbing", "trousers": "cloth",
                     "shirt": "cloth"},
        "face": {
            "hairline": "cropped", "eyes": "monolid", "eye_col": (52, 40, 32),
            "brows": "thin_grey", "mouth": "flat", "age": 0.95, "stubble": 0.25,
            "moustache": "thin", "cheeks": "hollow",
        },
    },

    # --- 2. Dona Celeste, the market gossip -------------------------------
    "celeste": {
        "title": "DONA CELESTE  (the market gossip)",
        "scale": 0.90,
        "notes": [
            'Where/when: bench by the market and townhall plaza, mornings to lunch.  Rumours that mark the map; small errands.',
            'Look: short heavyset lady in her 60s, dyed auburn set curls, reading glasses, silver earrings, red lipstick,',
            'navy floral dress, open oatmeal cardigan, stockings, low brown shoes, chimarrao gourd in her left hand.',
            'guesses: hair colour, the dress print. Her shopping cart and red thermos will be separate props next to her bench.',
        ],
        "swatches": [
            ("skin",         (0.84, 0.64, 0.52)),
            ("skin_shadow",  (0.70, 0.50, 0.40)),
            ("hair",         (0.44, 0.20, 0.14)),   # dyed auburn, set in curls
            ("hair_dark",    (0.32, 0.14, 0.10)),
            ("dress",        (0.20, 0.32, 0.46)),   # navy floral dress
            ("dress_dark",   (0.14, 0.22, 0.32)),
            ("cardigan",     (0.72, 0.64, 0.52)),   # oatmeal knit cardigan
            ("cardigan_dark", (0.56, 0.49, 0.39)),
            ("stocking",     (0.64, 0.47, 0.37)),   # nude support stockings
            ("shoe",         (0.30, 0.20, 0.14)),   # brown low-heel shoes
            ("gourd",        (0.42, 0.30, 0.16)),   # chimarrao cuia
            ("silver",       (0.74, 0.74, 0.72)),   # bomba, earrings, glasses chain
            ("mate",         (0.36, 0.52, 0.22)),   # erva-mate green
            ("lip",          (0.66, 0.26, 0.28)),   # lipstick
            ("button",       (0.82, 0.78, 0.68)),
            ("thermos",      (0.62, 0.16, 0.14)),   # red thermos
        ],
        "patterns": {"hair": "curls", "hair_dark": "curls", "dress": "floral", "dress_dark": "floral", "cardigan": "knit",
                     "cardigan_dark": "knit", "stocking": "sheer", "gourd": "gourd",
                     "shoe": "leather", "silver": "metal", "thermos": "metal"},
        "face": {
            "hairline": "curls", "eyes": "round", "eye_col": (70, 48, 30),
            "brows": "pencilled", "mouth": "smile", "age": 0.7, "lipstick": True,
            "glasses": True, "cheeks": "rosy",
        },
    },

    # --- 3. Biel, the delivery kid ----------------------------------------
    "biel": {
        "title": "BIEL  (the delivery kid)",
        "scale": 0.92,
        "notes": [
            'Where/when: riding around the district by day, the ferry pier at night.  Paid informant; delivery jobs.',
            'Look: skinny 15-year-old, buzz cut, oversized red football jersey (no real club), long black shorts,',
            'green flip-flops, orange delivery bag across his chest, thin fake-gold chain.',
            'guesses: jersey colour (red, kept generic), bag colour. His bike will be a separate prop/vehicle.',
        ],
        "swatches": [
            ("skin",         (0.46, 0.31, 0.22)),
            ("skin_shadow",  (0.36, 0.24, 0.17)),
            ("hair",         (0.08, 0.07, 0.06)),   # tight buzz cut with a shaved line
            ("jersey",       (0.66, 0.12, 0.13)),   # oversized red football jersey
            ("jersey_light", (0.78, 0.18, 0.18)),
            ("jersey_trim",  (0.90, 0.88, 0.84)),   # white collar and cuffs
            ("shorts",       (0.14, 0.15, 0.17)),   # black basketball shorts
            ("shorts_trim",  (0.86, 0.84, 0.80)),
            ("flipflop",     (0.20, 0.46, 0.30)),   # green havaianas-style flip-flops
            ("sole",         (0.90, 0.80, 0.30)),   # yellow sole
            ("bag",          (0.86, 0.52, 0.12)),   # orange delivery bag
            ("bag_dark",     (0.60, 0.34, 0.08)),
            ("strap",        (0.12, 0.12, 0.12)),
            ("lip",          (0.42, 0.26, 0.22)),
            ("chain",        (0.78, 0.68, 0.36)),   # thin fake-gold chain
            ("jersey_dark",  (0.40, 0.07, 0.08)),   # inside of the jersey
            ("shorts_dark",  (0.07, 0.07, 0.08)),
        ],
        "patterns": {"jersey": "mesh", "jersey_light": "mesh", "jersey_trim": "cloth",
                     "shorts": "nylon", "shorts_trim": "cloth", "bag": "vinyl",
                     "bag_dark": "vinyl", "strap": "webbing", "flipflop": "rubber",
                     "chain": "metal"},
        "face": {
            "hairline": "buzz", "eyes": "big", "eye_col": (40, 26, 18),
            "brows": "young", "mouth": "smirk", "age": 0.0,
        },
    },

    # --- 4. Rita, the boteco owner ----------------------------------------
    "rita": {
        "title": "RITA  (the boteco owner)",
        "scale": 0.95,
        "notes": [
            'Where/when: behind the counter of her boteco near the dock gate, evenings and nights.  Food and drinks; overhear tips.',
            'Look: 40s, dark hair pulled back in a bun, gold hoops, eyeliner, charcoal tank top, oxblood canvas bar apron,',
            'dark jeans, black work sneakers, black-and-grey sleeve tattoos (waves and a red koi) on her forearms, bar towel on her shoulder.',
            'guesses: tattoo design and placement, apron colour.',
        ],
        "swatches": [
            ("skin",         (0.74, 0.54, 0.40)),
            ("skin_shadow",  (0.60, 0.42, 0.31)),
            ("hair",         (0.10, 0.07, 0.06)),   # near-black, tied up in a bun
            ("tattoo",       (0.74, 0.54, 0.40)),   # forearm skin with sleeve tattoos
            ("tank",         (0.20, 0.20, 0.21)),   # charcoal tank top
            ("tank_dark",    (0.13, 0.13, 0.14)),
            ("apron",        (0.40, 0.18, 0.14)),   # oxblood canvas bar apron
            ("apron_dark",   (0.28, 0.12, 0.10)),
            ("denim",        (0.18, 0.22, 0.30)),   # dark jeans
            ("denim_dark",   (0.12, 0.15, 0.21)),
            ("shoe",         (0.08, 0.08, 0.08)),   # black work sneakers
            ("sole",         (0.80, 0.78, 0.74)),
            ("towel",        (0.82, 0.80, 0.72)),   # bar towel with blue stripes
            ("gold",         (0.80, 0.66, 0.30)),   # hoop earrings
            ("lip",          (0.52, 0.30, 0.28)),
            ("strap",        (0.22, 0.10, 0.08)),
        ],
        "patterns": {"hair": "strands", "tank": "rib", "tank_dark": "rib", "apron": "canvas", "apron_dark": "canvas",
                     "denim": "denim", "denim_dark": "denim", "towel": "towel",
                     "tattoo": "tattoo", "gold": "metal", "shoe": "leather"},
        "face": {
            "hairline": "pulled_back", "eyes": "liner", "eye_col": (48, 32, 22),
            "brows": "arched", "mouth": "flat_firm", "age": 0.35, "earrings": True,
        },
    },

    # --- 5. Valdir, the retired detective ---------------------------------
    "valdir": {
        "title": "VALDIR  (the retired detective)",
        "scale": 0.98,
        "notes": [
            "Where/when: bench in the church square in the afternoon, Rita's bar at night.  Cold-case side jobs; detective perks.",
            "Look: late 60s, thinning grey hair, grey stubble, red drinker's nose and heavy eye bags, stained tan trench coat",
            'with the belt hanging loose, old brown-grey suit, yellowed shirt, loose plum tie, scuffed brown brogues, dark wood cane.',
            "guesses: coat colour, no hat (so he doesn't echo the gangsters' fedoras). He holds the cane in his right hand; the flask is hidden.",
        ],
        "swatches": [
            ("skin",         (0.82, 0.62, 0.52)),
            ("skin_shadow",  (0.66, 0.46, 0.38)),
            ("hair",         (0.62, 0.60, 0.58)),   # thinning grey, combed back badly
            ("stubble",      (0.56, 0.52, 0.50)),
            ("coat",         (0.50, 0.42, 0.30)),   # stained tan trench coat
            ("coat_light",   (0.58, 0.50, 0.36)),
            ("coat_dark",    (0.36, 0.30, 0.21)),
            ("suit",         (0.26, 0.24, 0.22)),   # old brown-grey suit
            ("suit_dark",    (0.18, 0.17, 0.16)),
            ("shirt",        (0.78, 0.76, 0.66)),   # yellowed shirt
            ("tie",          (0.28, 0.20, 0.30)),   # loosened plum tie
            ("shoe",         (0.16, 0.10, 0.07)),   # scuffed brown brogues
            ("cane",         (0.22, 0.14, 0.08)),   # dark wood cane
            ("button",       (0.30, 0.24, 0.16)),
            ("lip",          (0.58, 0.38, 0.36)),
            ("belt",         (0.42, 0.34, 0.22)),
        ],
        "patterns": {"hair": "strands", "coat": "gabardine", "coat_light": "gabardine", "coat_dark": "gabardine",
                     "suit": "cloth", "suit_dark": "cloth", "shirt": "cloth", "tie": "silk",
                     "shoe": "leather", "cane": "wood", "belt": "gabardine"},
        "face": {
            "hairline": "receding", "eyes": "baggy", "eye_col": (72, 80, 76),
            "brows": "bushy_grey", "mouth": "droop", "age": 0.8, "stubble": 0.45,
            "nose": "red", "cheeks": "ruddy",
        },
    },

    # --- Max, the detective's mechanic (car career) -----------------------
    "max": {
        "title": "MAX  (the mechanic)",
        "version": "v1",
        "scale": 0.97,
        "notes": [
            "Where/when: his garage (Oficina do Max) on the District 4 ring road, by the raceway, 7 AM to 9 PM.  Phones tips about wrecks; restores and tunes your cars.",
            "Look: stocky Brazilian in his late 50s, short grey hair, thick grey moustache, navy work coveralls with grease marks,",
            "sleeves rolled to the elbow, white name patch on the chest, red shop rag in the back pocket, worn brown work boots.",
            "guesses: coverall colour, no cap, the rag colour. He raced touring cars when he was young.",
        ],
        "swatches": [
            ("skin",         (0.72, 0.53, 0.40)),
            ("skin_shadow",  (0.58, 0.41, 0.30)),
            ("hair",         (0.60, 0.59, 0.57)),   # short grey hair
            ("stubble",      (0.50, 0.47, 0.44)),
            ("coverall",     (0.20, 0.25, 0.34)),   # navy work coveralls
            ("coverall_light", (0.25, 0.31, 0.41)),
            ("coverall_dark", (0.13, 0.16, 0.22)),
            ("patch",        (0.86, 0.85, 0.80)),   # white name patch
            ("zip",          (0.30, 0.31, 0.32)),
            ("rag",          (0.66, 0.16, 0.13)),   # red shop rag
            ("boot",         (0.30, 0.20, 0.13)),   # worn brown work boots
            ("sole",         (0.12, 0.11, 0.10)),
            ("lip",          (0.56, 0.38, 0.32)),
            ("lining",       (0.10, 0.12, 0.16)),
        ],
        "patterns": {"coverall": "greasy", "coverall_light": "greasy", "coverall_dark": "greasy",
                     "hair": "strands", "rag": "cloth", "boot": "leather", "zip": "metal", "patch": "stitched"},
        "face": {
            "hairline": "cropped", "eyes": "plain", "eye_col": (56, 40, 30),
            "brows": "bushy_grey", "mouth": "flat_firm", "age": 0.6, "stubble": 0.3,
            "moustache": "thick", "cheeks": "ruddy",
        },
    },
}

ORDER = ["tanaka", "celeste", "biel", "rita", "valdir"]
