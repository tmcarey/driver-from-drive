# EXIT STRATEGY — Empirical Scorecard

Every metric is computed by `tools/analyze.py` from artifacts on disk (`sim_results/<iter>/`, `shots/<iter>/`).
**A metric with no artifact scores 0.**

- Metric score: **1** = hit, **0.5** = within 25% of the target band (or a partial checklist), **0** = miss.
- Category score = 5 × mean(metric scores). **Total** = Σ(category × weight) / 5, out of 100.
- **Feel cap:** §1 Handling and §2 Juice are capped at **4.0 until the user has playtested** the build.
  The autonomous ceiling is therefore ~92.
- **Quality bar for handing over to a playtest:** gates green, total ≥ 80, and no category < 3.0.

| § | Category | Weight | Evidence |
|---|---|---|---|
| 0 | Hard gates | pass/fail | parse log, selftest, perf, sims |
| 1 | Handling | 20 | selftest benches |
| 2 | Juice | 20 | juice event log, run telemetry, shots |
| 3 | Threat & challenge | 20 | bot sims (good / novice / idle × seeds) |
| 4 | Road & world | 15 | road selftest, run telemetry |
| 5 | Pacing | 10 | run timelines |
| 6 | Visuals | 10 | shots + image metrics + vision review |
| 7 | HUD & audio | 5 | selftest node checks, event log |

## §0 Hard gates (any red → the iteration is not scored)
| Gate | Target |
|---|---|
| Parse/run | 0 `SCRIPT ERROR` / `ERROR` lines in any log |
| Selftest | 100% pass |
| Physics sanity | 0 NaN transforms; no body faster than 120 m/s |
| Perf | `--perf` (1080p, windowed, 60 s bot run): frame p95 ≤ 8.3 ms, p99 ≤ 12 ms on this RTX 4090 (a ×2 proxy for mid-range hardware) |
| Soak | 10 sim-minutes: node count growth < 10% after the first minute |

## §1 Handling (20) — `selftest.json.bench`
| # | Metric | Target |
|---|---|---|
| 1.1 | 0–100 km/h | 3.0–5.0 s |
| 1.2 | Top speed / nitro top speed | 170–200 / 225–260 km/h |
| 1.3 | Lane change of 3.7 m at 150 km/h | 0.5–1.0 s |
| 1.4 | Braking from 100–0 km/h | 25–45 m |
| 1.5 | Handbrake at 120 km/h: slip angle ≥ 15° within | ≤ 0.45 s, keeping ≥ 75% of speed after 1 s |
| 1.6 | Steer input → yaw-rate response (63%) | ≤ 0.12 s |
| 1.7 | Good bot off-road time | ≤ 3% |

## §2 Juice (20) — juice event log (`events[].channels`)
| # | Metric | Target |
|---|---|---|
| 2.1 | Channel coverage: light crash ≥ 3, heavy crash ≥ 6, near-miss ≥ 4, takedown ≥ 7, nitro ≥ 4, drift ≥ 3, shook ≥ 3 channels | 100% of the catalog |
| 2.2 | FOV dynamic range in a good run | ≥ 20° |
| 2.3 | Shake hygiene: trauma ≥ 0.9 held continuously | ≤ 1.2 s |
| 2.4 | Slow-mo share of run time | 1–6% |
| 2.5 | Major moments (takedown, heavy crash, shook, razor miss, roadblock dodge) | ≥ 1 per 12 s |
| 2.6 | Max simultaneous popups | ≤ 4 |
| 2.7 | Vision review "juiciness" (shots) | ≥ 4/5 |

## §3 Threat & challenge (20) — bot sims
| # | Metric | Target |
|---|---|---|
| 3.1 | Good bot escape rate | 60–90% |
| 3.2 | Novice bot median survival / escape rate | 60–160 s / 10–50% |
| 3.3 | Idle bot (throttle only, no dodging) dies | within 120 s in ≥ 80% of runs |
| 3.4 | Cop rams on the player per minute (good bot) | 2–10 |
| 3.5 | Takedowns per good run | 1–8 |
| 3.6 | Near-misses per minute (good bot) | 6–25 |
| 3.7 | Forced-exit roadblocks per good run | ≥ 2 |
| 3.8 | Fail-cause variety (non-idle failures) | no single cause > 75% |

## §4 Road & world (15)
| # | Metric | Target |
|---|---|---|
| 4.1 | Fork spacing (selftest, 20 km) | 100% within 600–1100 m |
| 4.2 | Warning lead time at the fork sign, at the player's speed | ≥ 4 s for 100% of forks |
| 4.3 | Road self-intersections (selftest, 20 km incl. ramps) | 0 |
| 4.4 | Min curve radius / share of distance curved | ≥ 250 m / ≥ 30% |
| 4.5 | Pop-ins: spawns within 150 m and in view | 0 |
| 4.6 | Good bot off-road | ≤ 3% (shared with 1.7) |
| 4.7 | Roadside prop density | ≥ 20 per 100 m |

## §5 Pacing (10)
| # | Metric | Target |
|---|---|---|
| 5.1 | First cop within 30 m | ≤ 6 s |
| 5.2 | Heat is monotonic and reaches 5 | by 150 s |
| 5.3 | Longest gap between medium+ events | ≤ 12 s |
| 5.4 | Good-bot run length | 150–200 s |
| 5.5 | Events/min in the last third vs the first third | ≥ 1.3× |

## §6 Visuals (10) — `shots/<iter>/`
| # | Metric | Target |
|---|---|---|
| 6.1 | Mean luminance / clipped pixels | 0.22–0.62 / ≤ 2% |
| 6.2 | Colourfulness (Hasler–Süsstrunk) | ≥ 25 |
| 6.3 | Vision review: composition, readability of the road, forks and cops, lighting | ≥ 4/5 |

## §7 HUD & audio (5)
| # | Metric | Target |
|---|---|---|
| 7.1 | HUD widgets present (speed, nitro, damage, heat, bust, radar, banner) | 7/7 |
| 7.2 | Every event type has an audio channel | 100% |
| 7.3 | Vision review: HUD legibility | ≥ 4/5 |

## Iteration log
| Iter | Change | Gates | §1 | §2 | §3 | §4 | §5 | §6 | §7 | Total | Notes |
|---|---|---|---|---|---|---|---|---|---|---|---|
