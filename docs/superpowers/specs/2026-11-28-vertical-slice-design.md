# Vertical slice design

Approved 2026-11-28 (approach A). Base design stays in `docs/GDD.md`; this file records only what the slice changes.

## Intent
A very fun third-person 1v1 slice with good animation and solid VFX. Fun comes from hit feel and animation timing, so depth beats breadth.

## Goals
- All M1–M2 combat from the GDD.
- Ren (X Bot) and Mei (Y Bot), 3 techniques and a super each.
- One cel-shaded ring-out stage, VFX, SFX, hit-stop, camera shake, super cinematics.
- HUD, character select, results, AI at Easy, Normal, Hard.
- Short Tournament Run with about 8 upgrades, using `FighterModifiers` and `run/`.

## Non-goals
Bo, Odo, extra stages, walls, Training mode, key rebinding, music beyond one loop, online play.

## Anti-goals
Floats or Godot physics in `sim/`. Hit timing that disagrees with the visible animation.

## Approaches
- **A, deep slice (picked):** two fighters, all combat, short run. Most tuning per move.
- **B, full M1–M4:** 4 fighters and 3 stages. Much less tuning per move.
- **C, M1–M3 only:** most polish, loses the run hook.

## Decisions
- The roadmap rule "no art before the M2 fun gate" is overridden for this slice.
- Animations are baked into Godot resources by `tools/bake_assets.gd`. Raw Mixamo FBX files are not committed.
- The view seeks attack clips from `move_tick`, so contact frames land on the first active tick.
- Movement is full 3D around the opponent, using integer square roots.
- SFX are synthesized by script if the library has none.

## Left to the builder
Frame data tuning, VFX look, UI layout, upgrade list.
