# M1–M3 Completion Implementation Plan

> **For agentic workers:** execute inline with superpowers:executing-plans.

**Goal:** close every M1–M3 gap that code can close.

**Architecture:** sim changes stay data-only and behaviour-identical; views read the same sim functions the sim uses.

**Tech Stack:** Godot 4.7.2, GDScript.

**Spec:** `../specs/2026-11-29-m1-m3-completion-design.md`

## Global Constraints
- No floats, Nodes or Godot physics in `sim/`.
- `sim/`, `input/` and `view/` never import `run/`.
- State hashes recorded before Task 1 stay identical after Tasks 1 and 2.
- No move retuning. No commits unless the user asks.
- Test: `godot --headless --path . --script res://tests/test_runner.gd`
- Flow: `godot --headless --path . --fixed-fps 60 --script res://tests/flow_runner.gd`

## Review Focus
- Save/load mid-match with hooks set gives the same hash (Task 2).
- Hotseat mirror match: both players stay distinguishable and each key set drives only its fighter (Task 4).
- Fighters crossing sides never flips the side camera (Task 4).
- Pause, rematch and quit from hotseat leave Versus and Tournament Run on AI and the over-shoulder camera (Task 4).
- A move with its own `boxes` hits only on the ticks and places authored (Task 1).

### Task 1: Per-tick hitboxes
**Files:** `sim/moves.gd`, `sim/sim.gd`, `tests/test_runner.gd`
**Produces:** move key `boxes: Array` (one entry per active tick, each an Array of `[forward, y, r]`); `Sim.attack_spheres(att: FighterState, m: Dictionary, tick: int, slack := 0) -> Array[Vector4i]` (x, y, z, radius; empty outside the active window); `Sim.attack_tick(att) -> int`.
- [ ] Tests: `test_boxes_default_expansion` (every move has `active` entries, each `[[reach*550/1000, y, r], [reach, y, r]]`, no two moves share an array) and `test_authored_boxes_drive_hits` (swap `heavy` boxes so only the last active tick reaches; no damage before it, damage on it; restore).
- [ ] Run, expect failure.
- [ ] Build `boxes` in `Moves._build()` when absent; `_attack_overlaps` takes the tick and uses `attack_spheres`. `ren_burst` gets `r: 380` and `_projectiles` reads it.
- [ ] Run tests and the golden script; hashes identical.

### Task 2: Event hooks
**Files:** `sim/fighter_modifiers.gd`, `sim/sim.gd`, `tests/test_runner.gd`
**Produces:** `FighterModifiers.on_round_start / on_perfect_dodge / on_launcher_hit / on_ring_out_knockback: Callable`; `Sim._hook(s, i, hook)`.
- [ ] Tests: one per hook, each asserting fire count and fighter index in an Array and a state write; plus not fired on a blocked launcher or a voluntary jump out; plus save/load mid-match hash with a state-writing hook.
- [ ] Run, expect failure. Implement at the spec's call sites. Run tests and golden script.

### Task 3: M2 mechanic tests
**Files:** `tests/test_runner.gd`, `sim/sim.gd` only if a test shows a GDD violation.
- [ ] `test_third_dodge_has_no_invuln`, `test_air_recovery_from_third_hit`, `test_wakeup_invuln_and_roll`, `test_double_jump_once`, `test_one_air_dash_per_airtime`, written from GDD §5.3–5.4.
- [ ] Run. Fix real violations; report tuning drift.

### Task 4: Hotseat
**Files:** `project.godot`, `input/kbm_input.gd`, `view/main.gd`, `view/match.gd`, `view/camera_rig.gd`, `view/hud.gd`, `tests/flow_runner.gd`
**Produces:** `KbmInput.sample(player := 0) -> InputFrame` (player 1 reads `p2_*`); match config key `hotseat: bool`; `CameraRig.side_view: bool`; title button `Hotseat test`.
- [ ] Flow test: open hotseat, start, each key set moves only its fighter, camera right vector keeps its sign after fighters swap, quit returns Versus to AI.
- [ ] Run, expect failure. Implement. P1-only strings become player-neutral in hotseat. Run flow.

### Task 5: Debug view
**Files:** create `view/hitbox_view.gd`; modify `view/match.gd`, `project.godot`, `tests/flow_runner.gd`
**Produces:** `HitboxView.update(state: GameState)`; action `debug_boxes` (backquote); visibility survives rematch.
- [ ] Flow test: toggling shows it; during an active tick the number of visible attack spheres equals `attack_spheres(...).size()`.
- [ ] Run, expect failure. Implement. Run flow.

### Task 6: Docs, visual check, frame rate
**Files:** `README.md`
- [ ] README: hotseat keys, backquote, correct the `tools/` and `data/` rows.
- [ ] Screenshots of hotseat and debug view.
- [ ] Export web to the scratchpad, serve locally, count `requestAnimationFrame` for 10 s in Chrome.
- [ ] Full tests, flow, `git status`.
