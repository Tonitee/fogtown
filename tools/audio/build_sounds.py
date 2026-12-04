#!/usr/bin/env python3
"""Builds the game's sound effects from CC0 recordings on Freesound.

    python3 tools/audio/build_sounds.py

Reads tools/audio/sounds.py, downloads each source recording's preview once
(cached in tools/audio/.cache, not in git), checks the licence is CC0, cuts
the takes, cleans them up and writes:

    audio/sfx/<sound>_<n>.ogg      one file per take, mono 22.05 kHz Vorbis
    audio/CREDITS.md               every recording used, its author and link
    scripts/audio/sound_bank.gd    how many takes each sound has

Ambience beds ({"loop": seconds}) are made seamless instead, by fading the
audio just past their end into their start, and matched by loudness.

Processing per take: cut, trim silence, short fades, a gentle high-pass and a
low-pass at 10 kHz (a touch of the period's soft top end without sounding
synthetic), then peak-normalised to -1 dBFS. Needs ffmpeg and numpy.
"""

import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
from sounds import SOUNDS, SOURCE_URL  # noqa: E402

CACHE = os.path.join(HERE, ".cache")
OUT = os.path.join(ROOT, "audio", "sfx")
RATE = 44100
OUT_RATE = 22050


def fetch(url: str) -> bytes:
    for attempt in range(6):
        try:
            time.sleep(2.0)
            req = urllib.request.Request(url, headers={"User-Agent": "fogtown-sound-builder"})
            return urllib.request.urlopen(req, timeout=60).read()
        except Exception as e:  # rate limits: back off and retry
            print("  retry", url, e)
            time.sleep(10 * (attempt + 1))
    raise SystemExit("could not fetch " + url)


def source(sid: int) -> dict:
    """Downloads a recording's preview and its page details, once."""
    os.makedirs(CACHE, exist_ok=True)
    meta_path = os.path.join(CACHE, "%d.json" % sid)
    audio_path = os.path.join(CACHE, "%d.ogg" % sid)
    if os.path.exists(meta_path) and os.path.exists(audio_path):
        return json.load(open(meta_path))
    page = fetch(SOURCE_URL % sid).decode("utf8", "replace")
    if "creativecommons.org/publicdomain/zero" not in page:
        raise SystemExit("sound %d is not CC0: refusing to use it" % sid)
    title = re.search(r'<meta property="og:title" content="([^"]*)"', page)
    m = re.search(r"https://cdn\.freesound\.org/previews/\d+/%d_\d+-[lh]q\.ogg" % sid, page)
    if not m:
        raise SystemExit("no preview found for %d" % sid)
    open(audio_path, "wb").write(fetch(m.group(0).replace("-lq.", "-hq.")))
    meta = {"id": sid, "title": html.unescape(title.group(1)) if title else str(sid),
            "url": SOURCE_URL % sid, "license": "CC0 1.0"}
    json.dump(meta, open(meta_path, "w"), indent=1)
    return meta


def load(sid: int) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", os.path.join(CACHE, "%d.ogg" % sid),
                          "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def envelope_db(x: np.ndarray, hop: int) -> np.ndarray:
    n = max(1, len(x) // hop)
    frames = x[: n * hop].reshape(n, hop)
    return 20.0 * np.log10(np.sqrt((frames ** 2).mean(axis=1)) + 1e-9)


def onsets(x: np.ndarray, min_gap=0.18) -> list:
    hop = int(RATE * 0.005)
    db = envelope_db(x, hop)
    peak = db.max()
    out, last = [], -10 ** 9
    for i in range(1, len(db)):
        rise = db[i] - db[max(0, i - 4)]
        if db[i] > peak - 18 and rise > 8 and (i - last) * hop / RATE > min_gap:
            out.append(max(0, (i - 4) * hop))  # a few ms before the rise
            last = i
    return out


def trim(x: np.ndarray, keep_tail=False) -> np.ndarray:
    hop = int(RATE * 0.005)
    db = envelope_db(x, hop)
    if len(db) == 0:
        return x
    loud = np.where(db > db.max() - 40)[0]
    attack = np.where(db > db.max() - 24)[0]       # starts on the hit, not on a scuff before it
    start = max(0, (attack[0] - 1) * hop)
    end = len(x) if keep_tail else min(len(x), (loud[-1] + 6) * hop)
    return x[start:end]


def fade(x: np.ndarray) -> np.ndarray:
    x = x.copy()
    a = min(len(x) // 4, int(RATE * 0.002))
    b = min(len(x) // 3, int(RATE * 0.04))
    if a > 0:
        x[:a] *= np.linspace(0.0, 1.0, a)
    if b > 0:
        x[-b:] *= np.linspace(1.0, 0.0, b) ** 2
    return x


def loop(x: np.ndarray, xfade: float) -> np.ndarray:
    """Makes a seamless loop: the audio just past the end fades into the start."""
    n = int(xfade * RATE)
    body, tail = x[:-n].copy(), x[-n:]
    ramp = np.linspace(0.0, 1.0, n)
    body[:n] = body[:n] * np.sqrt(ramp) + tail * np.sqrt(1.0 - ramp)
    return body


def write(x: np.ndarray, path: str, gain_db: float, rms_db=None, lowpass=10000) -> None:
    if rms_db is not None:   # beds are matched by loudness, not by peak
        x = x / (np.sqrt((x ** 2).mean()) + 1e-9) * 10 ** ((rms_db + gain_db) / 20.0)
        x = np.clip(x, -0.98, 0.98)
    else:
        x = x / (np.abs(x).max() + 1e-9) * 10 ** ((-1.0 + min(0.0, gain_db)) / 20.0)
    subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-af", "highpass=f=35,lowpass=f=%d" % lowpass, "-ar", str(OUT_RATE),
                    "-c:a", "libvorbis", "-q:a", "4", path],
                   input=x.astype(np.float32).tobytes(), check=True)
    # Vorbis can overshoot a little after filtering; fine at -1 dBFS.


def takes_for(spec) -> list:
    """Expands one manifest entry into [(sid, samples, options)]."""
    opts = {}
    if isinstance(spec[0], dict):
        opts, spec = spec[0], spec[1:]
    if spec[0] == "onsets":
        _, sid, t0, t1, count, length = spec
        x = load(sid)[int(t0 * RATE): int(t1 * RATE)]
        found = onsets(x)
        hits = []
        for i, s in enumerate(found):
            e = found[i + 1] - int(0.01 * RATE) if i + 1 < len(found) else len(x)
            e = min(e, s + int(length * RATE))
            seg = x[s:e]
            if len(seg) > RATE * 0.05:
                hits.append(seg)
        # keep the loudest, cleanest hits but spread across the recording
        hits.sort(key=lambda h: -np.abs(h).max())
        hits = hits[: max(count * 2, count)]
        step = max(1, len(hits) // count)
        return [(sid, h, opts) for h in hits[::step][:count]]
    sid, t0, t1 = spec
    t1 += opts.get("loop", 0.0)     # a loop needs its crossfade past the end
    return [(sid, load(sid)[int(t0 * RATE): int(t1 * RATE)], opts)]


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".ogg"):
            os.remove(os.path.join(OUT, f))
    used = {}
    counts = {}
    for name, specs in SOUNDS.items():
        n = 0
        for spec in specs:
            sid = spec[1] if spec[0] == "onsets" else spec[0]
            if isinstance(spec[0], dict):
                sid = spec[2] if spec[1] == "onsets" else spec[1]
            meta = source(sid)
            used.setdefault(sid, {"meta": meta, "sounds": set()})["sounds"].add(name)
            for _, x, opts in takes_for(spec):
                path = os.path.join(OUT, "%s_%d.ogg" % (name, n))
                if "loop" in opts:
                    write(loop(x, opts["loop"]), path, opts.get("gain", 0.0), rms_db=-22.0, lowpass=opts.get("lowpass", 10000))
                else:
                    x = trim(x, opts.get("keep_tail", False))
                    x = x[int(opts.get("skip", 0.0) * RATE):]
                    write(fade(x), path, opts.get("gain", 0.0))
                n += 1
        counts[name] = n
        print("%-14s %d takes" % (name, n))

    with open(os.path.join(ROOT, "audio", "CREDITS.md"), "w") as f:
        f.write("# Sound credits\n\n")
        f.write("Every sound effect in `audio/sfx/` is cut from the recordings below, all\n"
                "published on [Freesound](https://freesound.org) under **CC0 1.0** (public domain\n"
                "dedication): free for commercial use, no attribution required. We credit them\n"
                "anyway. Rebuild with `python3 tools/audio/build_sounds.py`.\n\n")
        f.write("| Recording | Used for | License |\n|---|---|---|\n")
        for sid in sorted(used):
            m = used[sid]["meta"]
            title = m["title"].replace("|", "/")
            f.write("| [%s](%s) | %s | %s |\n" % (title, m["url"], ", ".join(sorted(used[sid]["sounds"])), m["license"]))

    os.makedirs(os.path.join(ROOT, "scripts", "audio"), exist_ok=True)
    with open(os.path.join(ROOT, "scripts", "audio", "sound_bank.gd"), "w") as f:
        f.write("class_name SoundBank\n")
        f.write("## Generated by tools/audio/build_sounds.py: do not edit by hand.\n")
        f.write("## Recorded takes per sound, in res://audio/sfx/<sound>_<n>.ogg.\n\n")
        f.write("const TAKES := {\n")
        for name, n in counts.items():
            f.write('\t"%s": %d,\n' % (name, n))
        f.write("}\n")


if __name__ == "__main__":
    main()
