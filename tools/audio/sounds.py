"""Which recordings each game sound is cut from.

Every source is a Freesound upload under CC0 (public domain dedication), so
the game can ship them commercially with no attribution required. Credits are
still written to audio/CREDITS.md. build_sounds.py checks the licence on each
sound's page before using it and refuses anything that is not CC0.

Each sound is a list of takes; the game picks one at random each time it plays,
so repeated sounds never come out identical. A take is one of:

    (id, start, end)                         one cut, in seconds
    ("onsets", id, start, end, count, len)   up to `count` single hits found
                                             between start and end, each at
                                             most `len` seconds long

Optional settings for a take go in a dict as its first item:
    {"gain": dB (0 or less, after peak normalising), "keep_tail": True,
     "skip": seconds cut off the start (echo tails without the shot),
     "loop": crossfade seconds (a seamless ambience bed or engine loop),
     "lowpass": Hz for a loop (default 10000)}
"""

SOUNDS = {
    # --- guns ---------------------------------------------------------------
    "pistol": [
        (828786, 0.0, 0.9),            # Glock 19X
        (391846, 0.0, 0.9),
        (371440, 0.0, 0.9),
        (385811, 0.0, 0.9),
    ],
    "smg": [
        (855654, 0.0, 0.45),           # automatic rifle, single shot
        (855653, 0.0, 0.5),
        ("onsets", 723531, 0.0, 8.0, 3, 0.45),   # .22 rifle, close
    ],
    "shotgun": [
        (882375, 0.0, 1.6),            # SPAS 12
        (405504, 0.03, 1.6),
    ],
    "sniper": [
        (855608, 0.0, 1.4),            # M2010, in a field
    ],
    "enemy_gun": [
        (828786, 0.0, 0.9),
        (391846, 0.0, 0.9),
        (371440, 0.0, 0.9),
        (385811, 0.0, 0.9),
    ],
    "bolt": [
        (267895, 1.05, 2.5),           # Mosin-Nagant bolt, fast
        (706404, 0.0, 1.0),
    ],
    "mag_out": [
        (854499, 0.3, 0.75),
        (812532, 0.1, 0.45),
    ],
    "mag_in": [
        (854499, 1.25, 1.85),
    ],
    "rack": [
        (442560, 0.9, 1.45),           # Sig P229 slide
        (854499, 2.35, 2.85),
    ],
    "reload": [
        (812532, 0.1, 0.9),
    ],
    "dry_fire": [
        (674568, 0.0, 0.2),
        (842748, 0.0, 0.12),
    ],
    "casing": [
        ("onsets", 210102, 0.0, 12.0, 5, 0.5),
    ],
    "shell": [                         # a shell pushed into the shotgun tube
        (500293, 2.05, 2.55),
        (500293, 0.0, 0.4),
    ],
    "pump": [
        (673320, 0.45, 1.05),
        (673320, 2.9, 3.5),
    ],
    "swap": [                          # gun drawn from / put away in a holster
        (239959, 0.65, 1.3),
        (426314, 0.8, 1.2),
    ],
    # --- bodies -------------------------------------------------------------
    "punch": [
        ("onsets", 853588, 0.0, 15.6, 6, 0.3),
        (517744, 0.45, 0.8),
    ],
    "whiff": [
        (389590, 0.0, 0.25),
    ],
    "hurt": [
        (547209, 0.0, 0.3),
        (464486, 0.05, 0.5),
    ],
    "hit": [                           # a bullet hitting a body
        ("onsets", 423301, 0.0, 2.47, 6, 0.18),
    ],
    "headshot": [
        ("onsets", 423301, 0.0, 2.47, 6, 0.22),
    ],
    "kill": [
        ("onsets", 853588, 0.0, 15.6, 4, 0.35),
    ],
    "bandage": [
        (187338, 0.15, 0.42),          # tape torn off a roll
        (467721, 0.55, 1.0),
    ],
    # --- things -------------------------------------------------------------
    "pickup": [
        (494797, 0.03, 0.3),           # jacket rustle
    ],
    "cash": [
        (847350, 0.07, 0.36),
        (336571, 0.03, 0.5),
        (235272, 0.1, 0.85),
    ],
    "register": [
        (584168, 1.4, 3.2),
    ],
    "bite": [
        (494568, 0.25, 0.75),
        (494568, 3.35, 3.95),
        (774782, 1.75, 2.2),
    ],
    "sip": [
        (534336, 0.36, 0.95),
    ],
    "drop": [
        (872225, 0.06, 0.45),
    ],
    # --- doors and vehicles -------------------------------------------------
    "door_open": [
        (778462, 0.0, 0.85),           # wooden door hinge
    ],
    "car_door": [                      # car door shut
        (213563, 0.25, 0.9),
        (842580, 0.18, 0.6),
    ],
    "car_door_open": [
        (637193, 0.0, 0.75),
        (260078, 0.08, 0.9),
    ],
    "car_start": [
        (401558, 0.0, 2.5),
    ],
    "crank_fail": [
        (437995, 0.4, 4.2),
    ],
    "engine_die": [
        (250009, 12.3, 14.8),
    ],
    "crash": [
        (592388, 0.0, 2.3),            # with glass
        (151624, 0.0, 0.54),
    ],
    "explosion": [
        ({"keep_tail": True}, 165911, 0.6, 5.5),
    ],
    "fuel": [
        ({"gain": -6.0}, 787479, 20.0, 21.4),
    ],
    "horn": [
        (615566, 0.0, 0.7),            # old two-tone horn
    ],
    "bell": [
        (156064, 0.04, 0.55),
        (536554, 0.0, 1.3),
    ],
    "bike_lock": [
        (151624, 0.0, 0.3),
    ],
    "kickstand": [
        (78980, 1.75, 2.05),
        (78980, 0.45, 0.75),
    ],
    "metal_hit": [
        ("onsets", 534161, 0.0, 1.34, 3, 0.35),
    ],
    # --- gunfire at a distance (Sfx.gun) --------------------------------------
    "gun_tail": [                      # the street's echo, without the shot
        ({"skip": 0.09}, 815476, 0.0, 1.55),
        ({"skip": 0.12}, 855608, 0.0, 1.44),
        ({"skip": 0.1}, 723532, 0.3, 1.7),
        ({"skip": 0.1}, 723532, 3.1, 4.5),
        ({"skip": 0.1}, 876006, 0.0, 2.6),
    ],
    "gun_far": [                       # a shot a few streets away
        (541164, 0.0, 3.2),
        (876006, 0.0, 3.0),
        ("onsets", 723532, 0.0, 12.0, 3, 1.2),
    ],
    # --- the city around you (scripts/audio/ambience.gd) ---------------------
    "amb_city_day": [({"loop": 2.0}, 212146, 1.0, 24.0)],
    "amb_city_night": [({"loop": 2.0}, 413949, 30.0, 70.0)],
    "amb_harbor_day": [({"loop": 2.0}, 457613, 20.0, 80.0)],
    "amb_harbor_night": [({"loop": 2.0}, 501340, 60.0, 120.0)],
    "amb_water": [({"loop": 2.0}, 438839, 40.0, 90.0)],
    "amb_room": [({"loop": 2.0}, 565536, 4.0, 28.0)],
    "foghorn": [
        (507471, 1.0, 8.2),
        (541608, 0.0, 6.5),
    ],
    "dog_far": [
        (705299, 11.0, 17.0),
        (705299, 19.0, 25.0),
        (705299, 51.0, 58.0),
        (705299, 112.0, 119.0),
        (705299, 123.0, 130.0),
    ],
    # --- the raid handler's guard dog, close up ----------------------------------
    "dog_bark": [
        ("onsets", 479646, 0.0, 11.5, 6, 0.5),     # large dog barking outdoors
    ],
    "dog_growl": [
        (401820, 6.2, 8.6),
        (401820, 9.2, 10.7),
    ],
    "dog_snarl": [
        (479633, 6.0, 7.6),                         # snarling and attacking
        (479633, 14.0, 15.5),
        (479633, 30.0, 31.5),
    ],
    # --- engines, tyres, bikes (car.gd, bike.gd: loops pitched by speed) ----
    "engine_idle": [                   # each car picks one, so traffic varies
        ({"loop": 0.5}, 522225, 4.0, 20.0),     # Peugeot idling
        ({"loop": 0.5}, 577503, 3.0, 19.0),     # an older car idling
    ],
    "engine_load": [                   # pulling hard; pitched up and down with the revs
        ({"loop": 0.5}, 481726, 3.0, 20.0),
        ({"loop": 0.5}, 686742, 10.0, 18.0),    # 1976 Mini
    ],
    "road_noise": [({"loop": 1.0, "lowpass": 6000}, 795866, 60.0, 80.0)],
    "skid": [({"loop": 0.3}, 850041, 12.0, 20.0)],
    "freewheel": [({"loop": 0.2}, 545520, 9.0, 11.5)],
    "chain": [({"loop": 0.5}, 751077, 8.0, 15.0)],
    # --- footsteps (scripts/audio/footsteps.gd picks the surface) -----------
    "step_concrete": [
        ("onsets", 459964, 0.0, 19.8, 8, 0.3),
        ("onsets", 868548, 0.0, 6.0, 4, 0.3),
    ],
    "step_asphalt": [
        ("onsets", 637556, 0.0, 9.0, 8, 0.3),
        ("onsets", 777606, 0.0, 10.5, 4, 0.25),
    ],
    "step_stone": [
        ("onsets", 637555, 0.0, 7.07, 6, 0.3),
        ("onsets", 521590, 0.0, 3.55, 3, 0.3),
        ("onsets", 757207, 0.0, 4.19, 3, 0.3),
    ],
    "step_wood": [
        ("onsets", 426620, 0.0, 10.9, 8, 0.32),
        ("onsets", 881591, 0.0, 17.0, 4, 0.3),
    ],
    "step_tile": [
        ("onsets", 170506, 0.0, 22.7, 6, 0.3),
        ("onsets", 170501, 0.0, 18.0, 6, 0.25),
    ],
    "step_gravel": [
        ("onsets", 505831, 0.0, 14.0, 8, 0.32),
    ],
    # --- police tools (raids) -------------------------------------------------
    "pistol_suppressed": [
        (855656, 0.0, 0.6),            # suppressed handgun, one shot
        (827945, 0.0, 0.6),            # 1911, suppressed
    ],
    "bottle_smash": [
        (450780, 0.25, 2.4),           # beer bottle smashes on concrete
        ("onsets", 607910, 2.6, 12.5, 3, 1.2),
    ],
    "door_kick": [
        (452609, 0.0, 2.0),            # old wooden door kicked open
        (160213, 0.0, 1.0),
    ],
    "body_drag": [
        (481862, 2.9, 4.6),            # body dragged across a floor
        (578493, 4.0, 5.8),
    ],
    "flashlight": [
        (502506, 0.0, 0.12),
        (187335, 0.0, 0.25),
    ],
}

# Freesound pages, so the credits can name each recording and its author.
SOURCE_URL = "https://freesound.org/s/%d/"
