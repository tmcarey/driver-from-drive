"""EXIT STRATEGY scorecard. Usage: python tools/analyze.py <iter> [--playtested]

Reads sim_results/<iter>/ (selftest.json, run_*.json, perf.json, vision.json) and shots/<iter>/*.png,
scores every metric in SCORECARD.md and writes scores/<iter>.json.
"""
import glob
import json
import os
import statistics as st
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
it = sys.argv[1] if len(sys.argv) > 1 else "1"
playtested = "--playtested" in sys.argv
R = os.path.join(ROOT, "sim_results", it)


def load(p, default=None):
    try:
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def band(v, lo, hi):
    """1 inside [lo, hi]; 0.5 within 25% of the band; 0 otherwise. None -> 0 (no artifact)."""
    if v is None:
        return 0.0
    if lo <= v <= hi:
        return 1.0
    span = max(abs(hi - lo), abs(lo) * 0.25, abs(hi) * 0.25 if hi != float("inf") else 0)
    if lo - 0.25 * span <= v <= hi + 0.25 * span:
        return 0.5
    return 0.0


def at_least(v, lo):
    return band(v, lo, float("inf")) if v is not None else 0.0


def at_most(v, hi):
    if v is None:
        return 0.0
    if v <= hi:
        return 1.0
    return 0.5 if v <= hi * 1.25 else 0.0


sel = load(os.path.join(R, "selftest.json"), {})
perf = load(os.path.join(R, "perf.json"))
vision = load(os.path.join(R, "vision.json"), {})
runs = [load(p) for p in sorted(glob.glob(os.path.join(R, "run_*.json")))]
runs = [r for r in runs if r]
good = [r for r in runs if r.get("bot") == "good"]
novice = [r for r in runs if r.get("bot") == "novice"]
idle = [r for r in runs if r.get("bot") == "idle"]
bench = sel.get("bench", {})
road = sel.get("road", {})
M = {}  # metric -> (value, score)


def m(key, val, score):
    M[key] = {"value": val, "score": score}


def mean(xs):
    xs = [x for x in xs if x is not None]
    return sum(xs) / len(xs) if xs else None


# ---------------------------------------------------------------- gates
gates = {}
gates["selftest"] = bool(sel) and sel.get("fail", 1) == 0
errs = 0
for log in glob.glob(os.path.join(ROOT, "sim_results", f"*_{it}.log")):
    with open(log, encoding="utf-8", errors="ignore") as f:
        for line in f:
            if line.startswith("SCRIPT ERROR"):
                errs += 1
gates["script_errors"] = errs == 0
gates["physics_sanity"] = bool(runs) and all(r.get("nan_count", 0) == 0 and r.get("max_body_speed", 0) < 120 for r in runs)
if perf:
    gates["perf"] = perf["p95"] <= 8.3 and perf["p99"] <= 12.0
else:
    gates["perf"] = None
soak_ok = True
for r in good:
    tl = r.get("timeline", [])
    n60 = [s["nodes"] for s in tl if 55 <= s["t"] <= 65]
    nend = [s["nodes"] for s in tl[-10:]]
    if n60 and nend and max(nend) > 1.5 * mean(n60):
        soak_ok = False
gates["soak"] = soak_ok if good else None
gates_green = all(v is not False for v in gates.values())

# ---------------------------------------------------------------- §1 handling
m("1.1 0-100 s", bench.get("accel_0_100"), band(bench.get("accel_0_100"), 3.0, 5.0))
s12 = (band(bench.get("top_kmh"), 170, 200) + band(bench.get("nitro_top_kmh"), 225, 260)) / 2 if bench else 0
m("1.2 top/nitro km/h", [bench.get("top_kmh"), bench.get("nitro_top_kmh")], s12)
m("1.3 lane change s", bench.get("lane_change_s"), band(bench.get("lane_change_s"), 0.5, 1.0))
m("1.4 brake 100-0 m", bench.get("brake_100_0_m"), band(bench.get("brake_100_0_m"), 25, 45))
de, dk = bench.get("drift_entry_s"), bench.get("drift_speed_keep")
s15 = 0.0
if de is not None and dk is not None:
    s15 = (at_most(de, 0.45) if de > 0 else 0) * 0.5 + at_least(dk, 0.75) * 0.5
m("1.5 drift entry/keep", [de, dk], s15)
m("1.6 steer response s", bench.get("steer_response_s"), at_most(bench.get("steer_response_s"), 0.12))
off_good = mean([r["offroad_s"] / max(r["time"], 1) for r in good])
m("1.7 good offroad share", off_good, at_most(off_good, 0.03))

# ---------------------------------------------------------------- §2 juice
cat = sel.get("juice_catalog", {})
need = {"crash_light": 3, "crash_heavy": 6, "near_miss": 4, "takedown": 7, "nitro": 4, "drift": 3, "shook": 3}
cov = sum(1 for k, n in need.items() if len(cat.get(k, [])) >= n) / len(need)
m("2.1 channel coverage", cov, 1.0 if cov == 1 else (0.5 if cov >= 0.75 else 0))
fovr = mean([max(s["fov"] for s in r["timeline"]) - min(s["fov"] for s in r["timeline"]) for r in good if r.get("timeline")])
m("2.2 FOV range deg", fovr, at_least(fovr, 20))
hold = max([r.get("max_trauma_hold", 0) for r in runs], default=None)
m("2.3 trauma>=0.9 hold s", hold, at_most(hold, 1.2))
slow = mean([r["slow_time"] / max(r["time"], 1) for r in good])
m("2.4 slowmo share", slow, band(slow, 0.01, 0.06))
MAJOR = {"takedown", "crash_heavy", "shook", "razor", "roadblock_dodge"}
maj = mean([sum(1 for e in r["events"] if e["type"] in MAJOR) / max(r["time"], 1) * 12 for r in good])
m("2.5 major moments per 12s", maj, at_least(maj, 1.0))
mp = max([r.get("max_popups", 0) for r in runs], default=None)
m("2.6 max popups", mp, at_most(mp, 4))
m("2.7 vision juiciness", vision.get("juice"), at_least(vision.get("juice"), 4))

# ---------------------------------------------------------------- §3 threat
def esc_rate(rs):
    return sum(1 for r in rs if r["outcome"] == "escaped") / len(rs) if rs else None


m("3.1 good escape rate", esc_rate(good), band(esc_rate(good), 0.6, 0.9))
nov_med = st.median([r["time"] for r in novice]) if novice else None
s32 = (band(nov_med, 60, 160) + band(esc_rate(novice), 0.10, 0.50)) / 2 if novice else 0
m("3.2 novice median t / escape", [nov_med, esc_rate(novice)], s32)
idle_die = sum(1 for r in idle if r["outcome"] != "escaped" and r["time"] <= 120) / len(idle) if idle else None
m("3.3 idle dies <=120s share", idle_die, at_least(idle_die, 0.8))
rams = mean([r["counters"].get("rams_on_player", 0) / max(r["time"] / 60, 0.1) for r in good])
m("3.4 rams/min good", rams, band(rams, 2, 10))
tk = mean([r["counters"].get("takedowns", 0) for r in good])
m("3.5 takedowns/good run", tk, band(tk, 1, 8))
nm = mean([r["counters"].get("near_miss", 0) / max(r["time"] / 60, 0.1) for r in good])
m("3.6 near-miss/min good", nm, band(nm, 6, 25))
forced = mean([sum(1 for f in r["forks"] if f["block"] != 0) for r in good])
m("3.7 forced forks/good run", forced, at_least(forced, 2))
fails = [r["outcome"] for r in good + novice if r["outcome"] not in ("escaped",)]
if fails:
    top = max(fails.count(x) for x in set(fails)) / len(fails)
else:
    top = None
m("3.8 top fail-cause share", top, at_most(top, 0.75) if top is not None else 0.5)

# ---------------------------------------------------------------- §4 road
m("4.1 fork spacing in band", road.get("fork_in_band"), 1.0 if road.get("fork_in_band") == 1.0 else (0.5 if (road.get("fork_in_band") or 0) > 0.9 else 0))
leads = [300.0 / max(f["speed"], 1.0) for r in runs for f in r.get("forks", [])]
lead_min = min(leads) if leads else None
m("4.2 min warning lead s", lead_min, at_least(lead_min, 4.0))
m("4.3 intersections", road.get("intersections"), 1.0 if road.get("intersections") == 0 else 0.0)
s44 = (at_least(road.get("min_radius"), 250) + at_least(road.get("curved_share"), 0.3)) / 2 if road else 0
m("4.4 min radius / curved share", [road.get("min_radius"), road.get("curved_share")], s44)
pop = sum(r.get("popins", 0) for r in runs) if runs else None
m("4.5 pop-ins", pop, 1.0 if pop == 0 else (0.5 if pop is not None and pop <= 3 else 0))
m("4.6 good offroad", off_good, at_most(off_good, 0.03))
dens = mean([r["props"] / max(r["length_built"] / 100.0, 1) for r in runs])
m("4.7 props per 100 m", dens, at_least(dens, 20))

# ---------------------------------------------------------------- §5 pacing
fc = mean([r["first_cop_close"] for r in good + novice if r.get("first_cop_close", -1) >= 0])
m("5.1 first cop <30m s", fc, at_most(fc, 6))
heat_ok = []
for r in good:
    hs = [s["heat"] for s in r["timeline"]]
    mono = all(b >= a for a, b in zip(hs, hs[1:]))
    reach = any(s["heat"] >= 5 and s["t"] <= 150 for s in r["timeline"])
    heat_ok.append(mono and reach)
m("5.2 heat monotonic & 5 by 150s", mean([1.0 if x else 0.0 for x in heat_ok]), 1.0 if heat_ok and all(heat_ok) else (0.5 if any(heat_ok) else 0))
MED = {"near_miss", "razor", "crash_light", "crash_heavy", "takedown", "shook", "roadblock_dodge", "heat_up", "spikes", "drift", "nitro"}
gaps = []
for r in good:
    ts = [0.0] + sorted(e["t"] for e in r["events"] if e["type"] in MED) + [r["time"]]
    gaps.append(max(b - a for a, b in zip(ts, ts[1:])))
gap = max(gaps) if gaps else None
m("5.3 longest event gap s", gap, at_most(gap, 12))
glen = mean([r["time"] for r in good])
m("5.4 good run length s", glen, band(glen, 150, 200))
ratios = []
for r in good:
    T = r["time"]
    a = sum(1 for e in r["events"] if e["type"] in MED and e["t"] < T / 3)
    b = sum(1 for e in r["events"] if e["type"] in MED and e["t"] >= 2 * T / 3)
    if a > 0:
        ratios.append(b / a)
rr = mean(ratios)
m("5.5 last/first third events", rr, at_least(rr, 1.3))

# ---------------------------------------------------------------- §6 visuals
shots = sorted(glob.glob(os.path.join(ROOT, "shots", it, "*.png")))
lum = clip = colf = None
if shots:
    try:
        import numpy as np
        from PIL import Image
        L, C, CF = [], [], []
        for p in shots:
            a = np.asarray(Image.open(p).convert("RGB")).astype(np.float32) / 255.0
            y = 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]
            L.append(float(y.mean()))
            C.append(float(((y > 0.99) | (y < 0.01)).mean()))
            rg = a[..., 0] - a[..., 1]
            yb = 0.5 * (a[..., 0] + a[..., 1]) - a[..., 2]
            CF.append(float((np.sqrt(rg.std() ** 2 + yb.std() ** 2) + 0.3 * np.sqrt(rg.mean() ** 2 + yb.mean() ** 2)) * 255))
        lum, clip, colf = mean(L), max(C), mean(CF)
    except Exception as ex:  # noqa
        print("image metrics failed:", ex)
m("6.1 luminance / clipped", [lum, clip], (band(lum, 0.22, 0.62) + at_most(clip, 0.02)) / 2 if lum is not None else 0)
m("6.2 colourfulness", colf, at_least(colf, 25))
m("6.3 vision visuals", vision.get("visual"), at_least(vision.get("visual"), 4))

# ---------------------------------------------------------------- §7 hud/audio
hw = len(sel.get("hud_widgets", []))
m("7.1 HUD widgets", hw, 1.0 if hw == 7 else hw / 7 * 0.5)
aud = all("audio" in v for v in cat.values()) if cat else None
m("7.2 events with audio", aud, 1.0 if aud else 0)
m("7.3 vision HUD", vision.get("hud"), at_least(vision.get("hud"), 4))

# ---------------------------------------------------------------- totals
CATS = {1: ("Handling", 20), 2: ("Juice", 20), 3: ("Threat", 20), 4: ("Road & world", 15), 5: ("Pacing", 10), 6: ("Visuals", 10), 7: ("HUD & audio", 5)}
cat_scores = {}
for c, (name, w) in CATS.items():
    ms = [v["score"] for k, v in M.items() if k.startswith(f"{c}.")]
    sc = round(5 * sum(ms) / len(ms), 1) if ms else 0
    if c in (1, 2) and not playtested:
        sc = min(sc, 4.0)
    cat_scores[c] = sc
total = round(sum(cat_scores[c] * CATS[c][1] for c in CATS) / 5, 1)

print(f"=== EXIT STRATEGY scorecard — iter {it} ({len(runs)} runs: {len(good)} good / {len(novice)} novice / {len(idle)} idle)")
print("gates:", {k: ("n/a" if v is None else ("GREEN" if v else "RED")) for k, v in gates.items()})
for k, v in M.items():
    val = v["value"]
    if isinstance(val, float):
        val = round(val, 3)
    elif isinstance(val, list):
        val = [round(x, 3) if isinstance(x, float) else x for x in val]
    print(f"  {k:32s} {str(val):28s} {v['score']}")
for c, (name, w) in CATS.items():
    print(f"§{c} {name:14s} {cat_scores[c]:.1f}/5  (w{w})")
print(f"TOTAL {total}/100   gates {'GREEN' if gates_green else 'RED'}")
os.makedirs(os.path.join(ROOT, "scores"), exist_ok=True)
with open(os.path.join(ROOT, "scores", f"{it}.json"), "w", encoding="utf-8") as f:
    json.dump({"iter": it, "gates": gates, "metrics": M, "categories": cat_scores, "total": total}, f, indent=1)
