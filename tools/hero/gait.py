"""Foot-planted locomotion cycles for the shared humanoid rig.

The old gaits swung the legs on sine waves, so the feet slid on the street
and the steps came far too fast. Here each foot follows a real gait cycle in
the character's own frame: it lands, stays locked to the ground while the
body passes over it (heel rocker, flat foot, roll onto the ball), lifts and
swings forward to the next landing. build_hero.make_actions turns the ankle
targets into thigh / shin / foot rotations with a two-bone IK, so a foot on
the ground moves backwards at exactly the travel speed and never slips.

Units are metres and seconds. Character frame: x = left, f = forward, u = up,
origin on the ground under the hips. Each clip is authored for one travel
speed (Gait.speed); the game must use the same number as the clip's
reference speed (scripts/player.gd *_ANIM_SPEED) so the feet stay planted.

Reference numbers (healthy adults): walking about 100-125 steps/min with each
foot on the ground about 60% of the cycle; running 160-185 steps/min with
about 25-30% contact and a flight phase.
"""
import math
from dataclasses import dataclass, replace

# Foot geometry, measured from the shoe mesh in build_hero.build_body:
# ankle joint 0.09 above the sole, heel 0.096 behind it, toe tip 0.204 in
# front. The shoe is one rigid piece (no toe joint), so the push-off rolls
# over the front of the sole rather than the ball of the foot.
ANKLE_H = 0.09
HEEL_BACK = 0.096
BALL_FWD = 0.19
HIP_X = 0.095


@dataclass
class Gait:
    speed: float              # m/s the clip travels at
    cadence: float            # steps per minute (two steps per cycle)
    duty: float               # fraction of the cycle a foot is on the ground
    heel_strike: float        # foot pitch at contact (rad, toe up +)
    toe_off: float            # foot pitch at lift-off (rad, toe down -)
    heel_roll: float          # fraction of the cycle spent rolling off the heel
    ball_roll: float          # fraction of the cycle spent rolling onto the ball
    hip_h: float              # mean hip-joint drop below standing (m, +down)
    bob: float                # hip height swing (m, peak to peak)
    run: bool = False         # bob phase: walkers are highest over the foot, runners lowest
    sway: float = 0.0         # hips shift over the stance foot (m)
    yaw: float = 0.0          # pelvis turns with the swinging leg (rad)
    tilt: float = 0.0         # pelvis drops on the swing side (rad)
    lean: float = 0.0         # whole-trunk forward lean (rad)
    lift: float = 0.10        # extra ankle height at the top of the swing (m)
    lift_at: float = 0.35     # where in the swing the foot is highest (0..1)
    kick: float = 0.0         # running heel flick: ankle drawn up behind (m)
    reach: float = -1.0       # where the heel lands ahead of the hip (m); < 0 = auto (see fit_reach)
    turn: float = 0.0         # pelvis turned toward the travel direction (rad, + left)
    stance_w: float = 0.10    # half the gap between the feet (m)
    direction: float = 0.0    # travel direction, rad from forward, + to the left
    swing: str = ""           # name of a measured joint-angle set (SWING_REF) the swinging leg follows

    @property
    def period(self) -> float:
        return 120.0 / self.cadence

    @property
    def stride(self) -> float:
        return self.speed * self.period


def _hermite(p0, p1, m0, m1, t):
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * p0 + (t3 - 2 * t2 + t) * m0
            + (-2 * t3 + 3 * t2) * p1 + (t3 - t2) * m1)


def _rot(x, y, a):
    """Rotate (forward, up) by a, toe-up positive."""
    c, s = math.cos(a), math.sin(a)
    return x * c - y * s, x * s + y * c


def _ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def stance(g: Gait, ph: float, along: float):
    """Foot on the ground. ph = 0 at contact, g.duty at lift-off.
    along = the forward component of travel (1 forward, 0 sideways) scales
    the heel-toe roll. Returns (distance along travel from the hip, ankle up,
    pitch)."""
    d0 = max(g.reach, 0.0)                                  # contact point (heel) ahead of the hip
    travel = g.speed * g.period * ph              # how far the ground has moved back
    hs, to = g.heel_strike * along, g.toe_off * max(along, 0.35)
    if ph < g.heel_roll:                          # heel rocker: pivot on the heel
        a = hs * (1 - _ease(ph / g.heel_roll))
        heel = d0 - travel
        x, y = _rot(HEEL_BACK, ANKLE_H, a)
        return heel + x, y, a
    flat_end = g.duty - g.ball_roll
    if ph < flat_end:                             # foot flat
        return d0 - travel + HEEL_BACK, ANKLE_H, 0.0
    # forefoot rocker: the heel comes up, pivot on the ball
    u = (ph - flat_end) / g.ball_roll
    a = to * u * u
    ball = d0 - travel + HEEL_BACK + BALL_FWD
    x, y = _rot(-BALL_FWD, ANKLE_H, a)
    return ball + x, y, a


def foot(g: Gait, ph: float):
    """Ankle target and foot pitch for one foot at cycle phase ph (0..1,
    0 = contact). Returns (along, up, pitch), along measured in the travel
    direction from the hip."""
    ph %= 1.0
    along = max(0.0, math.cos(g.direction))
    if ph < g.duty:
        return stance(g, ph, along)
    # swing: Hermite from lift-off to the next contact, matching the stance
    # velocities at both ends so the foot doesn't snap as it leaves the ground
    eps = 1e-3
    a0 = stance(g, g.duty - eps, along)
    a0b = stance(g, g.duty - 2 * eps, along)
    a1 = stance(g, 0.0, along)
    a1b = stance(g, eps, along)
    sw = 1.0 - g.duty
    t = (ph - g.duty) / sw
    if g.swing:
        return _swing_measured(g, ph, t, a0, a1)
    out = []
    for i in range(3):
        v0 = (a0[i] - a0b[i]) / eps * sw
        v1 = (a1b[i] - a1[i]) / eps * sw
        out.append(_hermite(a0[i], a1[i], v0, v1, t))
    # lift: a bump that peaks early, so the toe clears and the leg then
    # reaches forward and settles onto the heel
    k = g.lift_at
    if t < k:
        bump = math.sin(0.5 * math.pi * t / k) ** 2
    else:
        bump = math.cos(0.5 * math.pi * (t - k) / (1 - k)) ** 2
    out[1] += g.lift * bump
    # running heel flick: right after lift-off the shin folds up behind
    if g.kick:
        fl = math.sin(math.pi * min(1.0, t / 0.6)) ** 2 if t < 0.6 else 0.0
        out[1] += g.kick * fl
        out[0] -= 0.25 * g.kick * fl * along
    # toe swings from pointed (lift-off) through level to up (contact)
    out[2] = _hermite(a0[2], a1[2], 0.0, 0.0, _ease(t * 1.15))
    # never let the heel or the toe dip through the street mid-swing
    out[1] = max(out[1], clearance(out[2]) + 0.012 * math.sin(math.pi * t))
    return tuple(out)


# Measured sagittal joint angles (deg) over one stride, from heel strike,
# after published gait-lab averages (Winter; Novacheck's running review):
# (cycle fraction, hip flexion +, knee flexion +, ankle dorsiflexion +).
# Only the swing (from toe-off) is used; the stance stays foot-locked.
SWING_REF = {
    # brisk walk, toe-off at 60%
    "walk": (0.60, [(0.00, 30, 4, 0), (0.15, 22, 18, -4), (0.40, 0, 6, 8), (0.50, -10, 8, 10),
                    (0.60, -6, 36, -16), (0.70, 14, 60, -8), (0.80, 28, 48, 0), (0.90, 32, 20, 2),
                    (1.00, 30, 4, 0)]),
    # easy jog, toe-off at 36%
    "jog": (0.36, [(0.00, 32, 18, 4), (0.12, 22, 38, 16), (0.36, -8, 20, -18), (0.48, 12, 62, -10),
                   (0.62, 30, 88, -2), (0.76, 40, 64, 2), (0.88, 37, 34, 6), (1.00, 32, 18, 4)]),
    # sprint, toe-off at 22%
    "run": (0.22, [(0.00, 40, 24, 2), (0.10, 28, 40, 12), (0.22, -12, 20, -22), (0.34, 8, 70, -14),
                   (0.48, 35, 115, -4), (0.62, 58, 100, 2), (0.78, 58, 50, 6), (0.90, 48, 28, 4),
                   (1.00, 40, 24, 2)]),
}
THIGH = 0.41
SHIN = 0.40


def _catmull(keys, x, col):
    """Smooth periodic interpolation of column col of a key table at x (0..1)."""
    n = len(keys) - 1                     # last key repeats the first
    x %= 1.0
    i = 0
    while i < n - 1 and keys[i + 1][0] <= x:
        i += 1
    x0, x1 = keys[i][0], keys[i + 1][0]
    u = (x - x0) / (x1 - x0)
    p0 = keys[(i - 1) % n][col]
    p1, p2 = keys[i][col], keys[i + 1][col]
    p3 = keys[(i + 2) % n][col] if i + 2 <= n else keys[1][col]
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u
                  + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u)


def _fk(g, x):
    """Ankle (along, below hip) and foot pitch from the measured angles at cycle fraction x."""
    keys = SWING_REF[g.swing][1]
    hip = math.radians(_catmull(keys, x, 1))
    knee = math.radians(_catmull(keys, x, 2))
    ank = math.radians(_catmull(keys, x, 3))
    shank = hip - knee                    # shin angle from vertical, ankle forward +
    along = THIGH * math.sin(hip) + SHIN * math.sin(shank)
    down = THIGH * math.cos(hip) + SHIN * math.cos(shank)
    return along, down, ank + shank


def _swing_measured(g, ph, t, a0, a1):
    """Swinging foot driven by measured hip and knee angles, so the knee
    folds and the shin swings through the way a real leg does. The small
    gaps to the foot-locked stance at lift-off and contact are faded in."""
    to = SWING_REF[g.swing][0]
    def at(tt):
        x = to + (1.0 - to) * tt
        along, down, pitch = _fk(g, x)
        hip_u = 0.90 + hips(g, (g.duty + (1 - g.duty) * tt) * 2 * math.pi)["loc"][1]
        return along, hip_u - down, pitch
    s0, s1, cur = at(0.0), at(1.0), at(t)
    w = _ease(t)
    out = [cur[i] + (a0[i] - s0[i]) * (1 - w) + (a1[i] - s1[i]) * w for i in range(3)]
    out[1] = max(out[1], clearance(out[2]) + 0.01 * math.sin(math.pi * t))
    return tuple(out)


def clearance(pitch):
    """Ankle height that puts the lowest point of the shoe on the ground."""
    toe = _rot(BALL_FWD + 0.014, -ANKLE_H, pitch)[1]
    heel = _rot(-HEEL_BACK, -ANKLE_H, pitch)[1]
    return -min(toe, heel)


def legs(g: Gait, p: float):
    """IK targets for both feet. p = cycle angle 0..2pi; the left foot lands
    at 0. When stepping sideways the pelvis is turned toward the travel
    direction (g.turn) and the legs walk a diagonal in the pelvis' frame,
    the way people move sideways quickly while keeping their eyes on
    something; the feet point where the pelvis points."""
    g = fitted(g)
    ph = p / (2 * math.pi)
    d = g.direction - g.turn                     # travel direction seen from the pelvis
    dx, df = math.sin(d), math.cos(d)
    mid = 0.5 * (stance(g, 0.0, max(0.0, df))[0] + stance(g, g.duty, max(0.0, df))[0])
    c, s = math.cos(g.turn), math.sin(g.turn)
    ik = {}
    for side, k, off in (("L", 1, 0.0), ("R", -1, 0.5)):
        along, up, pitch = foot(g, ph + off)
        # both feet share one sideways offset per position along the line,
        # so the swinging foot always passes its partner 2 * stance_w clear
        xp = k * g.stance_w + dx * (along - mid)
        fp = df * along
        ik[side] = {"ankle": (xp * c + fp * s, -xp * s + fp * c, up), "pitch": pitch, "yaw": g.turn}
    return ik


def fitted(g: Gait) -> Gait:
    """Fills in an automatic landing point: the heel lands where the leg is
    as stretched at contact as it is at push-off, so the step is centred
    under the hip."""
    if g.reach >= 0:
        return g
    key = (g.speed, g.cadence, g.duty, g.heel_strike, g.toe_off, g.hip_h, g.bob, g.direction, g.turn)
    if key in _FIT:
        return replace(g, reach=_FIT[key])
    df = max(0.0, math.cos(g.direction - g.turn))
    best = None
    for i in range(121):
        r = i * 0.005
        h = replace(g, reach=r)
        worst = 0.0
        for j in range(41):
            ph = g.duty * j / 40
            along, up, _ = stance(h, ph, df)
            hip_u = 0.90 + hips(h, ph * 2 * math.pi, abs_phase=True)["loc"][1]
            worst = max(worst, math.hypot(along, hip_u - up))
        if best is None or worst < best[0]:
            best = (worst, r)
    _FIT[key] = best[1]
    return replace(g, reach=best[1])


_FIT = {}
_LEG = 0.81   # hip joint to ankle, thigh + shin


def max_stretch(g: Gait) -> float:
    """Longest hip-to-ankle distance over the stance, as a fraction of the leg."""
    g = fitted(g)
    df = max(0.0, math.cos(g.direction - g.turn))
    worst = 0.0
    for j in range(41):
        ph = g.duty * j / 40
        along, up, _ = stance(g, ph, df)
        hip_u = 0.90 + hips(g, ph * 2 * math.pi, abs_phase=True)["loc"][1]
        worst = max(worst, math.hypot(along, hip_u - up))
    return worst / _LEG


def hips(g: Gait, p: float, abs_phase=False):
    """Pelvis motion for the cycle: height, side sway, turn, tilt."""
    ph = p / (2 * math.pi)
    mid = g.duty * 0.5 if g.run else 0.25
    c2 = math.cos(4 * math.pi * (ph - mid))
    up = -g.hip_h + (0.5 * g.bob * c2 if not g.run else -0.5 * g.bob * c2)
    side = g.sway * math.cos(2 * math.pi * (ph - 0.25))
    yaw = g.turn + g.yaw * math.cos(2 * math.pi * ph)
    tilt = g.tilt * math.cos(2 * math.pi * (ph - 0.25))
    return {"loc": (side, up, 0.0), "rot": (g.lean, yaw, tilt)}


# ---------------------------------------------------------------- the clips
# Walk speed is set in scripts/player.gd (WALK_SPEED) and must match.
WALK = Gait(speed=1.9, cadence=128, duty=0.60, heel_strike=0.30, toe_off=-0.70,
            heel_roll=0.10, ball_roll=0.20, hip_h=0.035, bob=0.035, swing="walk",
            sway=0.022, yaw=0.08, tilt=0.04, lean=0.03, lift=0.05, lift_at=0.30)
RUN = Gait(speed=6.5, cadence=178, duty=0.22, heel_strike=0.10, toe_off=-1.00,
           heel_roll=0.04, ball_roll=0.12, hip_h=0.045, bob=0.06, run=True,
           sway=0.008, yaw=0.10, tilt=0.03, lean=0.14, lift=0.08, lift_at=0.55,
           swing="run")
# Default pace: an easy city jog (scripts/player.gd JOG_SPEED).
JOG = Gait(speed=3.6, cadence=166, duty=0.36, heel_strike=0.16, toe_off=-0.75,
           heel_roll=0.06, ball_roll=0.14, hip_h=0.06, bob=0.05, run=True,
           sway=0.012, yaw=0.09, tilt=0.03, lean=0.07, lift=0.08, lift_at=0.45,
           swing="jog")
CROUCH = Gait(speed=1.5, cadence=108, duty=0.62, heel_strike=0.12, toe_off=-0.60,
              heel_roll=0.08, ball_roll=0.18, hip_h=0.17, bob=0.018,
              sway=0.03, yaw=0.06, tilt=0.03, lean=0.0, lift=0.07, lift_at=0.35,
              stance_w=0.12)
# An older person's unhurried stroll (the Harbor neighbours, scripts/world/
# neighbour.gd STROLL_SPEED): short steps, slower cadence, feet kept low,
# a slight forward stoop.
STROLL = Gait(speed=1.15, cadence=102, duty=0.62, heel_strike=0.16, toe_off=-0.65,
              heel_roll=0.10, ball_roll=0.22, hip_h=0.06, bob=0.022,
              sway=0.025, yaw=0.05, tilt=0.03, lean=0.07, lift=0.035, lift_at=0.30,
              stance_w=0.11)
# Aiming / combat footwork in any direction (scripts/player.gd AIM_SPEED).
STRAFE = Gait(speed=1.5, cadence=128, duty=0.58, heel_strike=0.22, toe_off=-0.85,
              heel_roll=0.10, ball_roll=0.20, hip_h=0.06, bob=0.03,
              sway=0.015, yaw=0.05, tilt=0.03, lean=0.04, lift=0.05, lift_at=0.32,
              stance_w=0.11)


def with_direction(g: Gait, deg: float, turn_deg: float = 0.0) -> Gait:
    return replace(g, direction=math.radians(deg), turn=math.radians(turn_deg))
