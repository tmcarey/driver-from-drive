# EXIT STRATEGY — Vertical Slice Plan

Arcade highway police-chase game (incremental layer comes later). This slice is **driving only**:
2–3 minutes of escalating pursuit on an endless highway, ending in ESCAPED / BUSTED / WRECKED.

## 1. What a senior arcade-racing designer would add that wasn't asked for

| Area | What a pro does | Why |
|---|---|---|
| **Handling model** | A custom arcade model on a `RigidBody3D` (planar: Y-position and X/Z rotation locked) instead of `VehicleBody3D`. Tire forces are hand-authored: speed-sensitive steering, lateral grip damping, a handbrake drift that keeps speed, nitro. Collisions stay physical, so rams and spin-outs come for free. | `VehicleBody3D` is a sim that fights you. Arcade games (Burnout, GTA, Need for Speed) fake grip and keep momentum. |
| **Cold open** | The run starts at 120 km/h with a cop already on your bumper and the siren on. There's no menu and no 0 km/h start. | The first 5 seconds sell the fantasy. |
| **Telegraphing** | Overhead gantry signs at −300 m, an amber "ROADBLOCK — EXIT NOW" board, flashing lights visible through the fog, a HUD banner with the distance, and a radar that draws the fork. | Forced-exit gameplay is only fair if it's readable at 200 km/h (≥ 4 s of warning). |
| **Shaking cops at forks** | Cops that are on the wrong branch once the roads separate "lose" you (+SHOOK popup). | This makes exits a skill move (a late dive), not just a corridor. |
| **Risk/reward loop** | Near-misses, drifting and slipstreaming fill the nitro. Nitro outruns cops. Takedowns (cops wrecked by traffic or barriers) give slow-mo and score. | Gives the "flow" Burnout found. It's also where the incremental economy will hook in later. |
| **Juice stack** | Speed FOV, speed lines, trauma camera shake, hitstop/slow-mo, sparks, debris, skid marks, tire smoke, nitro flame, body roll and pitch, siren Doppler, a procedural engine with gear shifts, impact SFX, popups, combo. | "Juicy" has to be measurable channels, not vibes. |
| **Pacing arc** | A 5-step heat timeline over 3:00 (1 cop → roadblocks → spike strips and boxing in), a golden-hour → dusk lighting shift, and a final "SAFEHOUSE EXIT". | A slice needs a beginning, middle and climax, not an endless loop. |
| **Bots as players** | Three autopilot skill levels (good / novice / idle) play hundreds of seeded runs headless. | That's how you tune difficulty bands and catch regressions without a human. |
| **Determinism** | Seeded road, traffic and AI, fixed-fps sims, and scripted shot cameras. | Score changes between iterations must come from the code, not RNG. |

**Raw data and tools:** Godot 4.7 (Jolt, GDScript), Kenney Car Kit, City Roads, Nature, Impact Sounds and Particle packs, and
procedural audio synthesized at boot (engine, siren, screech, wind, whoosh). Evidence comes from telemetry JSON per run,
a juice event log, frame-time capture, screenshot sets, and `tools/analyze.py` → `scores/<iter>.json`.
Reference anchors: Burnout 3 (near-miss/takedown loop), GTA V (wanted level, roadblocks, PIT), Need for Speed: Most Wanted 2005 (pursuit escalation and HUD).

**How a pro verifies it:** hard gates (no script errors, selftest, perf, NaN/soak) → handling benches with numbers
(0–100 km/h, lane-change time, drift entry, braking distance) → bot difficulty bands → event-rate and pacing
graphs → screenshot review → finally a human playtest. Feel can't be fully verified without a human, so feel categories are
capped until the user plays.

## 2. The stronger prompt (what we're actually building)

> Build a Godot 4.7 vertical slice of an arcade highway police-chase game, 2–3 minutes long and with no
> incremental mechanics yet. Requirements:
> 1. **Car:** an arcade handling model with responsive, speed-sensitive steering, a handbrake drift that keeps speed,
>    nitro that's earned by near-misses, drifts and slipstreaming, believable body roll and pitch, and spinning and steering wheels.
>    Targets: 0–100 km/h in 3–5 s, top speed about 185 km/h (about 245 km/h on nitro), a 150 km/h lane change in ≤ 1 s.
> 2. **Highway:** endless, procedurally generated and seeded, 3 lanes, gentle curves with eased curvature, a median
>    barrier, and grass, trees and lights roadside. Every 650–1000 m a **fork/exit** peels off to the right and becomes
>    a new highway. Forks are telegraphed by gantry signs ≥ 4 s ahead.
> 3. **Traffic:** lane-following civilians of several types and speeds. They queue behind obstacles, sometimes take exits,
>    and spin out when hit. Density ramps up with heat.
> 4. **Police:** cops spawn behind, chase, line up PITs and side-swipes, box you in at high heat, and get wrecked by
>    traffic (that's a takedown). From heat 2, **roadblocks** sit right after an exit on the branch you must not take,
>    so you have to exit. Cops on the wrong branch at a fork are shaken off. Being stopped next to a cop fills a bust meter.
> 5. **Run arc:** cold open at speed, a 5-step heat timeline, a golden-hour→dusk shift, and a final safehouse exit to win.
>    The run ends as ESCAPED, BUSTED or WRECKED, with stats and instant restart.
> 6. **Juice and HUD:** everything in §1's juice stack, plus a speedometer, nitro and damage bars, heat stars, a bust meter,
>    a radar with the road and forks, warning banners and combo popups.
> 7. **Verification:** `--selftest`, `--sim good|novice|idle|all`, `--perf` and `--shots` modes, telemetry JSON, and an
>    `analyze.py` scorecard. Iterate until the scorecard bar is met, then hand over for a playtest.

## 3. Architecture (GDScript, all procedural from `scenes/main.tscn`)

| File | Role |
|---|---|
| `main.gd` | Boot, CLI modes, input map, world setup, heat timeline, win/lose, restart |
| `road_net.gd` | Road paths (turtle with eased curvature), forks, chunk meshes, barrier colliders, props, queries |
| `car.gd` | Shared arcade vehicle (player/traffic/cop), damage via Δv, visuals (roll, wheels, lights) |
| `traffic.gd` | Spawning, lane-following, queuing, fork choice |
| `police.gd` | Cop spawning, chase/ram/box/lost states, roadblocks, spike strips, bust meter |
| `bot.gd` | Autopilot for the player car (good / novice / idle) |
| `cam.gd` | Chase camera, FOV, trauma shake |
| `juice.gd` | Shake/hitstop/slow-mo/popup hub, plus the juice event log |
| `fx.gd` | Sparks, smoke, skid marks, debris, nitro flame |
| `sfx.gd` | Procedural engine/siren/screech/wind/whoosh and Kenney impacts |
| `hud.gd` | HUD, radar, banners, popups, end screen |
| `telemetry.gd` | Per-run metrics → `sim_results/<tag>/*.json` |
| `selftest.gd` | Unit and bench tests |
| `tools/analyze.py` | Scorecard computation |
