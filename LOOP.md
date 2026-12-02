# EXIT STRATEGY — Iteration Loop

1. **PICK** the metric with the largest weight × (5 − category score). Playtest complaints jump the queue.
2. **HYPOTHESISE** in one line: "Changing X should move M from a to b because …"
3. **CHANGE** one system at a time.
4. **GATES:** parse check → `--selftest`. If red, fix or revert.
5. **MEASURE:** `--sim all` (headless, fixed fps) → `--perf` → `--shots` → `tools/analyze.py <iter>`.
6. **REVIEW** the shots visually (composition, readability, juice). Anti-Goodhart: if a number goes up but the shots look worse, the shots win.
7. **DECIDE:** keep the change, or revert it if any category drops by more than 0.5 without an intended trade-off.
8. **LOG** a row in SCORECARD.md, including what wasn't verified.

## Commands (run from the project folder)
```powershell
$G = "C:\Users\tcare\Desktop\GODOT\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
& $G --path . --headless --import
& $G --path . --headless -- --selftest --iter 1
& $G --path . --headless --fixed-fps 120 -- --sim all --runs 6 --iter 1
& $G --path . -- --perf --iter 1
& $G --path . -- --shots --iter 1
python tools/analyze.py 1
```
Play it: `& $G --path .` — W/S or the triggers to drive, A/D or the stick to steer, Space for handbrake, Shift for nitro, R to restart.
