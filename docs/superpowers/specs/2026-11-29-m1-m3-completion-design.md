# M1–M3 completion design

Approved 2026-11-29 (approach A). Base design stays in `docs/GDD.md`.

## Intent
Close every M1–M3 gap in `docs/ROADMAP.md` that code can close, so the M2 fun gate can be run on a complete build.

## Goals
- Hitboxes authored per active tick in move data (HANDOFF rule 6).
- Debug hitbox view.
- 2-player hotseat on one keyboard.
- Four sim event hooks, empty by default.
- Direct tests for dodge anti-spam, air recovery, wake-up, double jump and air dash.
- A browser frame-rate measurement.

## Non-goals
Final character art, Bo, Odo, retuning moves, per-tick hurtboxes (the body capsule stays), moving moves to data files, anything in M4.

## Anti-goals
A refactor that silently changes combat. State hashes recorded before the change must match after it.

## Approaches
- **A, code now, art after the fun gate (picked).** Follows "don't start art before M2 passes". M3 stays open on art.
- **B, new Ren and Mei models now.** Closes more of M3, costs sourcing and retargeting risk before the gate.
- **C, restyle the mannequins.** Cheap, still not final art.

## Decisions
- **Hitboxes:** the move table stays a GDScript const in `sim/moves.gd`. `reach`, `y` and `r` remain as shorthand and expand into `boxes`: one list per active tick of `[forward, height, radius]` spheres. A move may author `boxes` itself. The overlap test and the debug view call the same sphere function.
- **Hooks:** `Callable` fields on `FighterModifiers`, called as `hook.call(state, fighter_index)`. They may only write to the state, and anything they remember must be a state field.
  - `on_round_start`: each time the intro ends and the fight begins, both fighters.
  - `on_perfect_dodge`: the dodger, once per dodge.
  - `on_launcher_hit`: the attacker, when a launcher lands unblocked.
  - `on_ring_out_knockback`: the attacker, when a launched opponent crosses the ring edge outward.
- **Hotseat:** P1 keeps WASD and mouse, plus V and B as keyboard light and heavy so two people fit at one keyboard. P2: arrows, J light, K heavy, L jump, Right Shift block, P throw, U I O techniques (U+I super), M charge. A side camera keeps both players in view and takes whichever side is nearer, so it never flips. Controls stay relative to the opponent. Local versus is post-beta in `BETA_SCOPE.md`, so the menu button is labelled "Hotseat test".
- **Debug view:** backquote toggles it. It draws live attack spheres, hurt capsules, projectiles and the throw reach.

## Left to the builder
Overlay colours, hotseat HUD wording.

## Needs a human
"Feels punchy" (M1), the 5-playtester gate (M2), the stranger test and final art (M3).
