"""Clips for hideout raids, built on the shared skeleton by build_hero.py.

Hand pick-ups (floor, table, long gun), the takedown from behind (attacker
and victim, played together), surrender and handcuffing, lockpicking, and
a few guard routines (smoking, working at a counter, playing cards).

Same conventions as build_hero.py: he faces -Y, hips loc is (side, up,
forward) in the hips bone's frame, positive X rotation bends a joint
forward (thigh up, spine over, arm raised in front, elbow and knee fold),
"_ik" plants the feet at (x, forward, up) ankle targets. Realistic timing:
a floor pick-up about 1.1 s, a table one 0.75 s, a choke hold 3.2 s.

Key poses are blended with a smoothstep; feet IK targets are blended too.
`make(bh)` returns the (name, pose_fn, seconds) list; the pick-up reach
points (where the hand closes on the item, character space) are in REACH
and printed by build_hero so the game can line the player up with the item.
"""
import math

ANK = 0.09


def _ik(lx, lf, rx, rf, lu=ANK, ru=ANK, lp=0.0, rp=0.0, ly=0.08, ry=-0.08):
    return {"L": {"ankle": (lx, lf, lu), "pitch": lp, "yaw": ly},
            "R": {"ankle": (rx, rf, ru), "pitch": rp, "yaw": ry}}


def blend(bh, keys, t):
    plain = [(k, {b: v for b, v in pose.items() if b != "_ik"}) for k, pose in keys]
    out = bh._blend_keys(plain, t)
    if "_ik" not in keys[0][1]:
        return out
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            break
    u = min(1.0, max(0.0, (t - t0) / (t1 - t0)))
    u = u * u * (3 - 2 * u)
    ik = {}
    for side in ("L", "R"):
        A, B = a["_ik"][side], b["_ik"][side]
        ik[side] = {"ankle": tuple(x + (y - x) * u for x, y in zip(A["ankle"], B["ankle"])),
                    "pitch": A["pitch"] + (B["pitch"] - A["pitch"]) * u,
                    "yaw": A.get("yaw", 0.0) + (B.get("yaw", 0.0) - A.get("yaw", 0.0)) * u}
    out["_ik"] = ik
    return out


def _stand_ik(bh):
    out = bh._stand()
    out["_ik"] = _ik(0.10, 0.0, -0.10, 0.0)
    return out


# ------------------------------------------------------------- pick-ups
# Floor: the left foot steps forward beside the item, both knees fold into a
# half squat (right heel comes up), the back stays fairly long, the eyes go
# to the item. The left hand reaches down past the left knee and closes on
# it; the right forearm rests on the right thigh. Then up again, the hand
# bringing the item to the inside pocket of the jacket on the way.
def pickup_floor_keys(bh):
    feet_down = _ik(0.13, 0.20, -0.10, -0.14, rp=0.55, ly=0.12, ry=-0.12)
    return [
        (0.0, _stand_ik(bh)),
        (0.18, {
            "hips": {"loc": (0.02, -0.08, 0.03), "rot": (0.12, 0.05, 0)},
            "spine": {"rot": (0.15, 0, 0)}, "chest": {"rot": (0.10, 0, 0)},
            "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.35, 0, 0)},
            "upper_arm.L": {"rot": (0.25, 0, 0.10)}, "forearm.L": {"rot": (0.25, 0, 0)},
            "upper_arm.R": {"rot": (0.15, 0, -0.08)}, "forearm.R": {"rot": (0.30, 0, 0)},
            "_ik": _ik(0.13, 0.20, -0.10, -0.10, ly=0.12, ry=-0.10),
        }),
        # the bottom of the squat: hand on the item
        (0.45, {
            "hips": {"loc": (0.04, -0.54, -0.06), "rot": (0.48, 0.10, 0.03)},
            "spine": {"rot": (0.46, 0.05, 0)}, "chest": {"rot": (0.26, 0.08, 0.04)},
            "neck": {"rot": (0.12, 0, 0)}, "head": {"rot": (0.25, 0.05, 0)},
            "upper_arm.L": {"rot": (1.22, 0, 0.0)}, "forearm.L": {"rot": (0.08, 0, 0)},
            "hand.L": {"rot": (0.30, 0, 0)},
            "upper_arm.R": {"rot": (0.70, 0, -0.10)}, "forearm.R": {"rot": (1.05, 0, 0)},
            "_ik": feet_down,
        }),
        # fingers close, a beat on it
        (0.55, {
            "hips": {"loc": (0.04, -0.53, -0.06), "rot": (0.46, 0.10, 0.03)},
            "spine": {"rot": (0.44, 0.05, 0)}, "chest": {"rot": (0.24, 0.08, 0.04)},
            "neck": {"rot": (0.12, 0, 0)}, "head": {"rot": (0.22, 0.05, 0)},
            "upper_arm.L": {"rot": (1.18, 0, 0.0)}, "forearm.L": {"rot": (0.20, 0, 0)},
            "hand.L": {"rot": (0.55, 0, 0)},
            "upper_arm.R": {"rot": (0.70, 0, -0.10)}, "forearm.R": {"rot": (1.05, 0, 0)},
            "_ik": feet_down,
        }),
        # rising, the item comes up to the chest
        (0.78, {
            "hips": {"loc": (0.02, -0.16, 0.0), "rot": (0.12, 0.04, 0)},
            "spine": {"rot": (0.10, 0, 0)}, "chest": {"rot": (0.04, -0.05, 0)},
            "neck": {"rot": (0.05, 0, 0)}, "head": {"rot": (0.10, 0, 0)},
            "upper_arm.L": {"rot": (0.30, 0.6, 0.05)}, "forearm.L": {"rot": (1.85, 0, 0)},
            "hand.L": {"rot": (0.20, 0, -0.3)},
            "upper_arm.R": {"rot": (0.25, 0, -0.08)}, "forearm.R": {"rot": (0.40, 0, 0)},
            "_ik": _ik(0.13, 0.18, -0.10, -0.08, ly=0.12, ry=-0.10),
        }),
        # into the inside pocket; the left foot comes back under him
        (0.90, {
            "hips": {"loc": (0.0, -0.03, 0.0), "rot": (0.03, 0, 0)},
            "chest": {"rot": (0.02, -0.06, 0)}, "head": {"rot": (0.05, 0, 0)},
            "upper_arm.L": {"rot": (0.15, 0.9, -0.15)}, "forearm.L": {"rot": (1.95, 0, 0)},
            "hand.L": {"rot": (0.10, 0, -0.5)},
            "upper_arm.R": {"rot": (0.05, 0, -0.07)}, "forearm.R": {"rot": (0.20, 0, 0)},
            "_ik": _ik(0.11, 0.06, -0.10, -0.02),
        }),
        (1.0, _stand_ik(bh)),
    ]


# Table height (about 0.8 m): a half step in, a lean from the hips, the left
# hand reaches out over the table edge and draws the item back to the pocket.
def pickup_table_keys(bh):
    return [
        (0.0, _stand_ik(bh)),
        (0.40, {
            "hips": {"loc": (0.02, -0.04, -0.02), "rot": (0.18, 0.08, 0)},
            "spine": {"rot": (0.20, 0.04, 0)}, "chest": {"rot": (0.12, 0.08, 0.02)},
            "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.30, 0, 0)},
            "upper_arm.L": {"rot": (0.95, 0, 0.05)}, "forearm.L": {"rot": (0.30, 0, 0)},
            "hand.L": {"rot": (0.25, 0, 0)},
            "upper_arm.R": {"rot": (0.10, 0, -0.08)}, "forearm.R": {"rot": (0.25, 0, 0)},
            "_ik": _ik(0.12, 0.16, -0.10, -0.06, ly=0.10, ry=-0.08),
        }),
        (0.52, {
            "hips": {"loc": (0.02, -0.04, -0.02), "rot": (0.18, 0.08, 0)},
            "spine": {"rot": (0.20, 0.04, 0)}, "chest": {"rot": (0.12, 0.08, 0.02)},
            "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.28, 0, 0)},
            "upper_arm.L": {"rot": (0.92, 0, 0.05)}, "forearm.L": {"rot": (0.40, 0, 0)},
            "hand.L": {"rot": (0.55, 0, 0)},
            "upper_arm.R": {"rot": (0.10, 0, -0.08)}, "forearm.R": {"rot": (0.25, 0, 0)},
            "_ik": _ik(0.12, 0.16, -0.10, -0.06, ly=0.10, ry=-0.08),
        }),
        (0.80, {
            "hips": {"loc": (0.0, -0.02, 0.0), "rot": (0.04, 0, 0)},
            "chest": {"rot": (0.02, -0.06, 0)}, "head": {"rot": (0.06, 0, 0)},
            "upper_arm.L": {"rot": (0.20, 0.9, -0.12)}, "forearm.L": {"rot": (1.95, 0, 0)},
            "hand.L": {"rot": (0.10, 0, -0.5)},
            "upper_arm.R": {"rot": (0.05, 0, -0.07)}, "forearm.R": {"rot": (0.20, 0, 0)},
            "_ik": _ik(0.11, 0.05, -0.10, -0.02),
        }),
        (1.0, _stand_ik(bh)),
    ]


# Long gun on the floor: a deeper squat with both hands, lift it across the
# body, a glance down at the action, then it goes up over the right shoulder
# (the game hands it to the back sling at the end).
def pickup_long_keys(bh):
    squat = _ik(0.16, 0.10, -0.16, -0.06, rp=0.45, ly=0.18, ry=-0.18)
    return [
        (0.0, _stand_ik(bh)),
        (0.30, {
            "hips": {"loc": (0, -0.52, -0.08), "rot": (0.45, 0, 0)},
            "spine": {"rot": (0.40, 0, 0)}, "chest": {"rot": (0.22, 0, 0)},
            "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.25, 0, 0)},
            "upper_arm.L": {"rot": (0.60, 0, 0.30)}, "forearm.L": {"rot": (0.10, 0, 0)},
            "hand.L": {"rot": (0.4, 0, 0)},
            "upper_arm.R": {"rot": (0.60, 0, -0.30)}, "forearm.R": {"rot": (0.10, 0, 0)},
            "hand.R": {"rot": (0.4, 0, 0)},
            "_ik": squat,
        }),
        (0.40, {
            "hips": {"loc": (0, -0.50, -0.08), "rot": (0.43, 0, 0)},
            "spine": {"rot": (0.38, 0, 0)}, "chest": {"rot": (0.20, 0, 0)},
            "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.22, 0, 0)},
            "upper_arm.L": {"rot": (0.58, 0, 0.30)}, "forearm.L": {"rot": (0.22, 0, 0)},
            "hand.L": {"rot": (0.6, 0, 0)},
            "upper_arm.R": {"rot": (0.58, 0, -0.30)}, "forearm.R": {"rot": (0.22, 0, 0)},
            "hand.R": {"rot": (0.6, 0, 0)},
            "_ik": squat,
        }),
        # up, gun across the chest, looks at it
        (0.62, {
            "hips": {"loc": (0, -0.05, 0), "rot": (0.05, 0, 0)},
            "spine": {"rot": (0.05, 0, 0)}, "chest": {"rot": (0.04, 0, 0)},
            "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.40, 0.10, 0)},
            "upper_arm.L": {"rot": (0.70, 0.4, 0.05)}, "forearm.L": {"rot": (1.35, 0, 0)},
            "upper_arm.R": {"rot": (0.55, -0.3, -0.05)}, "forearm.R": {"rot": (1.30, 0, 0)},
            "_ik": _ik(0.12, 0.04, -0.12, -0.03),
        }),
        (0.74, {
            "hips": {"loc": (0, -0.04, 0), "rot": (0.04, 0, 0)},
            "spine": {"rot": (0.05, 0, 0)}, "chest": {"rot": (0.04, -0.05, 0)},
            "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.38, 0.15, 0)},
            "upper_arm.L": {"rot": (0.72, 0.4, 0.05)}, "forearm.L": {"rot": (1.40, 0, 0)},
            "upper_arm.R": {"rot": (0.60, -0.3, -0.05)}, "forearm.R": {"rot": (1.35, 0, 0)},
            "_ik": _ik(0.12, 0.04, -0.12, -0.03),
        }),
        # right hand takes it up and over the shoulder
        (0.88, {
            "hips": {"loc": (0, -0.02, 0), "rot": (0.02, 0, 0)},
            "chest": {"rot": (0.02, -0.12, 0)}, "head": {"rot": (0.05, -0.1, 0)},
            "upper_arm.L": {"rot": (0.30, 0, 0.10)}, "forearm.L": {"rot": (0.60, 0, 0)},
            "upper_arm.R": {"rot": (2.30, 0, 0.10)}, "forearm.R": {"rot": (1.70, 0, 0)},
            "_ik": _ik(0.11, 0.02, -0.10, -0.01),
        }),
        (1.0, _stand_ik(bh)),
    ]


# ------------------------------------------------------------- takedown
# The attacker steps in behind, right forearm across the throat, left hand
# behind the head; leans back to take him off balance; holds while he
# struggles and weakens; follows him down to one knee and lays him face down;
# then stands. The victim's clip runs on the same clock. Victim origin = the
# attacker's origin + TAKEDOWN_GAP forward.
TAKEDOWN_GAP = 0.34
TAKEDOWN_SECS = 3.2


def takedown_keys(bh):
    lock = {
        "upper_arm.R": {"rot": (1.45, 0.5, 0.55)}, "forearm.R": {"rot": (1.75, 0, 0)}, "hand.R": {"rot": (0, 0, 0.3)},
        "upper_arm.L": {"rot": (1.55, 0, 0.30)}, "forearm.L": {"rot": (1.15, 0, 0)}, "hand.L": {"rot": (0.3, 0, 0)},
    }

    def k(hips_y, hips_z, lean, chest, ik, sway=0.0, arms=lock):
        out = {"hips": {"loc": (0, hips_y, hips_z), "rot": (lean, sway, 0)},
               "spine": {"rot": (chest, sway * 0.5, 0)}, "chest": {"rot": (chest, sway, 0)},
               "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.10, 0, 0.1)}, "_ik": ik}
        out.update(arms)
        return out

    wide = _ik(0.16, 0.10, -0.14, -0.22, ly=0.2, ry=-0.2)
    return [
        (0.0, _stand_ik(bh)),
        (0.08, k(-0.04, 0.05, 0.10, 0.05, _ik(0.12, 0.10, -0.12, -0.08))),
        (0.14, k(-0.10, -0.06, -0.08, -0.05, wide)),                       # locks and leans back
        (0.26, k(-0.12, -0.08, -0.06, -0.06, wide, 0.10)),                 # he struggles
        (0.38, k(-0.11, -0.07, -0.08, -0.05, wide, -0.12)),
        (0.50, k(-0.13, -0.08, -0.06, -0.06, wide, 0.06)),
        (0.60, k(-0.18, -0.05, 0.05, 0.02, wide)),                         # he goes limp
        # follows him down onto the right knee
        (0.78, {"hips": {"loc": (0, -0.46, 0.05), "rot": (0.35, 0, 0)},
                "spine": {"rot": (0.30, 0, 0)}, "chest": {"rot": (0.20, 0, 0)},
                "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.25, 0, 0)},
                "upper_arm.L": {"rot": (0.95, 0, 0.25)}, "forearm.L": {"rot": (0.50, 0, 0)},
                "upper_arm.R": {"rot": (0.90, 0, -0.20)}, "forearm.R": {"rot": (0.55, 0, 0)},
                "_ik": _ik(0.15, 0.22, -0.12, -0.42, ru=0.14, rp=1.2, ly=0.15, ry=-0.1)}),
        (0.88, {"hips": {"loc": (0, -0.46, 0.03), "rot": (0.30, 0, 0)},
                "spine": {"rot": (0.22, 0, 0)}, "chest": {"rot": (0.15, 0, 0)},
                "neck": {"rot": (0.05, 0, 0)}, "head": {"rot": (0.20, 0, 0)},
                "upper_arm.L": {"rot": (0.40, 0, 0.15)}, "forearm.L": {"rot": (0.60, 0, 0)},
                "upper_arm.R": {"rot": (0.35, 0, -0.15)}, "forearm.R": {"rot": (0.70, 0, 0)},
                "_ik": _ik(0.15, 0.22, -0.12, -0.42, ru=0.14, rp=1.2, ly=0.15, ry=-0.1)}),
        (1.0, _stand_ik(bh)),
    ]


def taken_down_keys(bh):
    grab = {
        "upper_arm.L": {"rot": (1.75, 0, -0.35)}, "forearm.L": {"rot": (1.70, 0, 0)}, "hand.L": {"rot": (0.4, 0, 0)},
        "upper_arm.R": {"rot": (1.70, 0, 0.30)}, "forearm.R": {"rot": (1.75, 0, 0)}, "hand.R": {"rot": (0.4, 0, 0)},
    }

    def held(hips_y, hips_z, sway, lt, rt, ls, rs):
        out = {"hips": {"loc": (0, hips_y, hips_z), "rot": (-0.12, sway, 0)},
               "spine": {"rot": (-0.12, sway * 0.5, 0)}, "chest": {"rot": (-0.18, sway, 0)},
               "neck": {"rot": (-0.25, 0, 0)}, "head": {"rot": (-0.35, -sway, 0)},
               "thigh.L": {"rot": (lt, 0, 0.06)}, "shin.L": {"rot": (ls, 0, 0)}, "foot.L": {"rot": (0.25, 0, 0)},
               "thigh.R": {"rot": (rt, 0, -0.06)}, "shin.R": {"rot": (rs, 0, 0)}, "foot.R": {"rot": (0.25, 0, 0)}}
        out.update(grab)
        return out

    fwd = bh.DIE_FWD_KEYS
    return [
        (0.0, bh._stand()),
        (0.08, held(-0.02, -0.04, 0.0, -0.05, -0.05, -0.05, -0.05)),
        (0.14, held(-0.06, -0.14, 0.05, -0.20, 0.05, -0.15, -0.30)),    # pulled back off his heels
        (0.26, held(-0.07, -0.15, -0.10, 0.30, -0.25, -0.60, -0.10)),   # kicks, twists
        (0.38, held(-0.06, -0.14, 0.12, -0.25, 0.35, -0.10, -0.70)),
        (0.50, held(-0.09, -0.15, -0.05, 0.15, 0.10, -0.40, -0.35)),
        # goes limp: arms drop, knees give
        (0.60, bh._limp_arms({
            "hips": {"loc": (0, -0.22, -0.12), "rot": (-0.05, 0, 0)},
            "spine": {"rot": (0.05, 0, 0)}, "chest": {"rot": (0.05, 0, 0)},
            "neck": {"rot": (0.30, 0, 0)}, "head": {"rot": (0.35, 0.2, 0)},
            "thigh.L": {"rot": (0.30, 0, 0.06)}, "shin.L": {"rot": (-0.70, 0, 0)}, "foot.L": {"rot": (0.30, 0, 0)},
            "thigh.R": {"rot": (0.35, 0, -0.06)}, "shin.R": {"rot": (-0.75, 0, 0)}, "foot.R": {"rot": (0.30, 0, 0)},
        }, 0.05, 0.10, 0.10, 0.2)),
        (0.74, fwd[4][1]),        # on his knees, trunk going over
        (0.90, fwd[5][1]),        # laid face down
        (1.0, fwd[5][1]),
    ]


# ------------------------------------------------------------- arrests
# Hands up (one-shot): both hands come up open beside the head, then he
# goes down onto his knees and laces his fingers behind his head.
def surrender_keys(bh):
    up = {"upper_arm.L": {"rot": (0.25, -1.45, 1.35)}, "forearm.L": {"rot": (1.55, 0, 0)}, "hand.L": {"rot": (-0.2, 0, 0)},
          "upper_arm.R": {"rot": (0.25, 1.45, -1.35)}, "forearm.R": {"rot": (1.55, 0, 0)}, "hand.R": {"rot": (-0.2, 0, 0)}}
    behind = {"upper_arm.L": {"rot": (0.45, -1.35, 1.55)}, "forearm.L": {"rot": (2.25, 0, 0)},
              "upper_arm.R": {"rot": (0.45, 1.35, -1.55)}, "forearm.R": {"rot": (2.25, 0, 0)}}
    a = {"hips": {"loc": (0, -0.01, -0.03), "rot": (-0.03, 0, 0)}, "chest": {"rot": (-0.04, 0, 0)},
         "head": {"rot": (-0.05, 0, 0)}, "thigh.L": {"rot": (0, 0, 0.05)}, "thigh.R": {"rot": (0, 0, -0.05)}}
    a.update(up)
    b = {"hips": {"loc": (0, -0.30, -0.05), "rot": (0.05, 0, 0)}, "chest": {"rot": (0.0, 0, 0)},
         "head": {"rot": (0.15, 0, 0)},
         "thigh.L": {"rot": (0.85, 0, 0.08)}, "shin.L": {"rot": (-1.20, 0, 0)}, "foot.L": {"rot": (0.35, 0, 0)},
         "thigh.R": {"rot": (0.15, 0, -0.08)}, "shin.R": {"rot": (-1.10, 0, 0)}, "foot.R": {"rot": (0.95, 0, 0)}}
    b.update(up)
    c = kneel(0.0)
    c.update(behind)
    c["head"] = {"rot": (0.30, 0, 0)}
    return [(0.0, bh._stand()), (0.15, a), (0.40, a), (0.70, b), (1.0, c)]


def kneel(s):
    """Upright on both knees, sat back a little on the heels."""
    return {
        "hips": {"loc": (0, -0.47 + 0.004 * s, -0.02), "rot": (0.02, 0, 0)},
        "spine": {"rot": (0.04 + 0.01 * s, 0, 0)}, "chest": {"rot": (0.06 + 0.012 * s, 0, 0)},
        "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.35, 0, 0)},
        "thigh.L": {"rot": (0.20, 0, 0.08)}, "shin.L": {"rot": (-1.85, 0, 0)}, "foot.L": {"rot": (-0.20, 0, 0)},
        "thigh.R": {"rot": (0.20, 0, -0.08)}, "shin.R": {"rot": (-1.85, 0, 0)}, "foot.R": {"rot": (-0.20, 0, 0)},
    }


CUFFED_ARMS = {"upper_arm.L": {"rot": (-0.40, 1.25, 0.12)}, "forearm.L": {"rot": (1.35, 0, 0)}, "hand.L": {"rot": (0, 0, -0.3)},
               "upper_arm.R": {"rot": (-0.40, -1.25, -0.12)}, "forearm.R": {"rot": (1.35, 0, 0)}, "hand.R": {"rot": (0, 0, 0.3)}}


def pose_cuffed_kneel(p):
    """On his knees, hands cuffed behind the back, head down, breathing."""
    out = kneel(math.sin(p))
    out.update(CUFFED_ARMS)
    out["head"] = {"rot": (0.45, 0.10 * math.sin(p * 0.5), 0)}
    return out


def cuffed_lie(bh):
    def pose(p):
        out = {b: dict(v) for b, v in bh.DIE_FWD_KEYS[5][1].items()}
        s = math.sin(p)
        out["chest"] = {"rot": (0.02 + 0.01 * s, -0.03, 0.02)}
        out.update({k: dict(v) for k, v in CUFFED_ARMS.items()})
        return out
    return pose


# The cop cuffing a man in front of him: down on the right knee, both hands
# out low to his wrists, a twist of the cuffs, and back up.
def cuff_keys(bh):
    knee = _ik(0.15, 0.20, -0.12, -0.42, ru=0.14, rp=1.2, ly=0.15, ry=-0.1)

    def down(ua, fa, sway):
        return {"hips": {"loc": (0, -0.46, 0.04), "rot": (0.40, sway, 0)},
                "spine": {"rot": (0.35, 0, 0)}, "chest": {"rot": (0.22, sway, 0)},
                "neck": {"rot": (0.10, 0, 0)}, "head": {"rot": (0.30, 0, 0)},
                "upper_arm.L": {"rot": (ua, 0, 0.12)}, "forearm.L": {"rot": (fa, 0, 0)},
                "upper_arm.R": {"rot": (ua, 0, -0.12)}, "forearm.R": {"rot": (fa, 0, 0)},
                "_ik": knee}
    return [
        (0.0, _stand_ik(bh)),
        (0.25, down(0.85, 0.45, 0.0)),
        (0.45, down(0.95, 0.70, 0.08)),
        (0.62, down(0.92, 0.75, -0.08)),
        (0.78, down(0.85, 0.55, 0.0)),
        (1.0, _stand_ik(bh)),
    ]


# ------------------------------------------------------------- lockpicking
def pose_lockpick(p):
    """Down on one knee at a door, face close to the lock (about 1 m up),
    left hand holding the tension wrench, right hand working the pick."""
    s = math.sin(p * 3)
    return {
        "hips": {"loc": (0, -0.44, 0.02), "rot": (0.25, 0, 0)},
        "spine": {"rot": (0.18, 0, 0)}, "chest": {"rot": (0.08, 0, 0)},
        "neck": {"rot": (-0.05, 0, 0)}, "head": {"rot": (0.0, 0.05 * math.sin(p), 0)},
        "upper_arm.L": {"rot": (1.05, 0, 0.05)}, "forearm.L": {"rot": (1.10, 0, 0)}, "hand.L": {"rot": (0.2, 0, 0.3)},
        "upper_arm.R": {"rot": (1.05 + 0.03 * s, 0, -0.08)}, "forearm.R": {"rot": (1.15 + 0.06 * s, 0, 0)},
        "hand.R": {"rot": (0.1 + 0.15 * s, 0, -0.2)},
        "_ik": _ik(0.15, 0.22, -0.12, -0.42, ru=0.14, rp=1.2, ly=0.15, ry=-0.1),
    }


# ------------------------------------------------------------- guard routines
def pose_smoke(p):
    """Standing smoking: weight on one leg, left hand in the pocket, the
    cigarette comes up to the lips about every 8 s, a long exhale."""
    t = (p / (2 * math.pi)) % 1.0
    u = 0.0
    if 0.10 < t < 0.40:
        u = math.sin((t - 0.10) / 0.30 * math.pi) ** 0.6
    b = math.sin(p * 2)
    return {
        "hips": {"loc": (0.03, -0.01, 0), "rot": (0, 0.05, -0.04)},
        "spine": {"rot": (0.01 * b, 0, 0.02)}, "chest": {"rot": (0.02 + 0.01 * b, 0, 0.02)},
        "neck": {"rot": (0.0, 0, 0)}, "head": {"rot": (0.04 - 0.10 * u, 0.25 * math.sin(p * 0.5), 0)},
        "upper_arm.L": {"rot": (-0.05, 0, 0.14)}, "forearm.L": {"rot": (0.55, 0, 0)}, "hand.L": {"rot": (0.3, 0, 0.2)},
        "upper_arm.R": {"rot": (0.25 + 0.55 * u, 0, -0.25 * (1 - u))}, "forearm.R": {"rot": (1.2 + 1.0 * u, 0, 0)},
        "hand.R": {"rot": (-0.4 * u, 0, 0)},
        "_ik": _ik(0.13, 0.04, -0.09, -0.03, ly=0.25, ry=-0.06),
    }


def pose_counter(p):
    """Working at a kitchen counter or packing table about 0.9 m high: a
    slight stoop, both forearms on the worktop, hands chopping / taping."""
    s = math.sin(p * 4)
    c = math.sin(p * 4 + 1.3)
    return {
        "hips": {"loc": (0, -0.02, -0.02), "rot": (0.10, 0, 0)},
        "spine": {"rot": (0.12, 0, 0)}, "chest": {"rot": (0.10, 0.03 * math.sin(p), 0)},
        "neck": {"rot": (0.15, 0, 0)}, "head": {"rot": (0.35, 0.08 * math.sin(p * 0.5), 0)},
        "upper_arm.L": {"rot": (0.55, 0, 0.18)}, "forearm.L": {"rot": (1.15 + 0.08 * c, 0, 0)},
        "upper_arm.R": {"rot": (0.55 + 0.05 * s, 0, -0.18)}, "forearm.R": {"rot": (1.15 + 0.15 * s, 0, 0)},
        "hand.R": {"rot": (0.25 * s, 0, 0)},
        "_ik": _ik(0.12, 0.02, -0.12, 0.0, ly=0.1, ry=-0.1),
    }


def sit_cards(bh):
    def pose(p):
        """At the card table: leaning in on the forearms, cards in the left hand,
        the right hand now and then reaching to the middle to play."""
        out, s = bh._sit_base(p, bh.SIT_DROP, 0.10, 0.30, bh.gait.ANKLE_H, look_amp=0.06)
        t = (p / (2 * math.pi)) % 1.0
        u = math.sin(min(1.0, max(0.0, (t - 0.55) / 0.25)) * math.pi) if 0.55 < t < 0.8 else 0.0
        out["spine"] = {"rot": (0.15 + 0.01 * s, 0, 0)}
        out["chest"] = {"rot": (0.15 + 0.012 * s, 0, 0)}
        out["head"] = {"rot": (0.30, 0.06 * math.sin(p * 0.5), 0)}
        out["upper_arm.L"] = {"rot": (0.70, 0.3, 0.10)}
        out["forearm.L"] = {"rot": (1.40, 0, 0)}
        out["hand.L"] = {"rot": (-0.3, 0, 0.4)}
        out["upper_arm.R"] = {"rot": (0.70 + 0.35 * u, 0, -0.12)}
        out["forearm.R"] = {"rot": (1.25 - 0.55 * u, 0, 0)}
        return out
    return pose


# ------------------------------------------------------------- police tools
# Kicking a door in: a front push kick with the sole flat, the heel driving
# through the lock side. The weight settles on the left leg, the arms come
# up for balance, the right knee chambers high, the leg drives out with the
# hips pushing behind it and the trunk leaning back to counter, then the foot
# comes back down in front. About 0.9 s; contact at 0.48 of it.
KICK_CONTACT = 0.48
PITCH = 1.0     # foot pitch at contact: sole flat against the door, toes up


def kick_door_keys(bh):
    arms_up = {
        "upper_arm.L": {"rot": (0.75, 0, 0.30)}, "forearm.L": {"rot": (1.25, 0, 0)},
        "upper_arm.R": {"rot": (0.55, 0, -0.35)}, "forearm.R": {"rot": (1.10, 0, 0)},
    }

    def k(hips, lean, chest, ik, arms=arms_up, head=0.05):
        out = {"hips": {"loc": hips, "rot": (lean, -0.12, 0)},
               "spine": {"rot": (chest, -0.05, 0)}, "chest": {"rot": (chest, -0.05, 0)},
               "neck": {"rot": (0.05, 0.08, 0)}, "head": {"rot": (head, 0.1, 0)}, "_ik": ik}
        out.update(arms)
        return out

    stance = (0.11, 0.02, ANK)
    return [
        (0.0, _stand_ik(bh)),
        # weight onto the left leg
        (0.16, k((0.05, -0.04, 0.0), 0.04, 0.02, _ik(0.11, 0.02, -0.10, -0.04, rp=0.2))),
        # knee up, chambered
        (0.34, k((0.05, -0.03, -0.02), -0.10, -0.04, _ik(0.11, 0.02, -0.09, 0.30, ru=0.62, rp=PITCH * 0.3, ry=-0.15))),
        # driven out, sole flat on the door: hips push in, trunk leans back
        (KICK_CONTACT, k((0.04, -0.02, 0.10), -0.26, -0.10, _ik(0.11, 0.02, -0.07, 0.72, ru=0.72, rp=PITCH, ry=-0.2), head=0.18)),
        (0.56, k((0.04, -0.02, 0.08), -0.22, -0.08, _ik(0.11, 0.02, -0.07, 0.68, ru=0.70, rp=PITCH * 0.95, ry=-0.2), head=0.15)),
        # back to the chamber
        (0.72, k((0.04, -0.03, 0.0), -0.08, -0.03, _ik(0.11, 0.02, -0.09, 0.30, ru=0.50, rp=PITCH * 0.2, ry=-0.12))),
        # foot down in front, weight comes forward
        (0.86, k((0.0, -0.04, 0.04), 0.06, 0.03, _ik(0.11, -0.02, -0.10, 0.18), head=0.08)),
        (1.0, _stand_ik(bh)),
    ]


# Dragging a body: walking backwards, bent at the hips with the knees soft,
# both hands low in front holding the man by the collar, short heavy steps.
# A loop (one cycle = two steps, 1.3 s).
def pose_drag(p):
    s = math.sin(p)
    c = math.cos(p)
    lift_l = max(0.0, -s) * 0.06
    lift_r = max(0.0, s) * 0.06
    return {
        "hips": {"loc": (0.02 * c, -0.16 + 0.015 * abs(s), -0.04), "rot": (0.55, 0.04 * c, 0)},
        "spine": {"rot": (0.25, 0, 0)}, "chest": {"rot": (0.12, -0.03 * c, 0)},
        "neck": {"rot": (-0.25, 0, 0)}, "head": {"rot": (-0.15, 0.05 * c, 0)},
        "upper_arm.L": {"rot": (0.95, 0, 0.12)}, "forearm.L": {"rot": (0.55, 0, 0)}, "hand.L": {"rot": (0.6, 0, 0.2)},
        "upper_arm.R": {"rot": (0.95, 0, -0.12)}, "forearm.R": {"rot": (0.55, 0, 0)}, "hand.R": {"rot": (0.6, 0, -0.2)},
        "_ik": _ik(0.13, 0.10 + 0.16 * c, -0.13, 0.10 - 0.16 * c, lu=ANK + lift_l, ru=ANK + lift_r),
    }


def make(bh):
    def clip(keys):
        return lambda p: blend(bh, keys, p / (2 * math.pi))
    return [
        ("pickup_floor", clip(pickup_floor_keys(bh)), 1.1),
        ("pickup_table", clip(pickup_table_keys(bh)), 0.75),
        ("pickup_long", clip(pickup_long_keys(bh)), 1.4),
        ("takedown", clip(takedown_keys(bh)), TAKEDOWN_SECS),
        ("taken_down", clip(taken_down_keys(bh)), TAKEDOWN_SECS),
        ("surrender", clip(surrender_keys(bh)), 1.8),
        ("cuffed_kneel", pose_cuffed_kneel, 4.0),
        ("cuffed_lie", cuffed_lie(bh), 4.0),
        ("cuff", clip(cuff_keys(bh)), 1.6),
        ("lockpick", pose_lockpick, 1.2),
        ("smoke", pose_smoke, 8.0),
        ("counter", pose_counter, 2.0),
        ("sit_cards", sit_cards(bh), 6.0),
        ("kick_door", clip(kick_door_keys(bh)), 0.9),
        ("drag", pose_drag, 1.3),
    ]


# Where the reaching hand closes on the item, sampled at these points of
# each clip (build_hero prints the left hand's tail position there).
REACH = {"pickup_floor": 0.50, "pickup_table": 0.48, "pickup_long": 0.36}
