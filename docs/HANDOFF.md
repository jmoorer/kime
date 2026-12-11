# HANDOFF — Kime

Read this first if you are a developer or AI coding agent joining the project. The full design is in GDD.md, the scope in BETA_SCOPE.md and the schedule in ROADMAP.md.

## What it is
An original 3D third-person 1v1 martial-arts fighter. It has the feel of tournament-era martial-arts anime and Smash-style air combos, with ring-outs on some stages. The beta is a web build played vs AI with keyboard and mouse.

## Confirmed decisions
- Engine: **Godot 4, GDScript**, web export (Compatibility renderer, single-threaded so it works on GitHub Pages without special headers)
- 1v1 vs AI for beta. Online PvP with rollback comes after beta.
- No flight. Jumps, a double jump, an air dash and air combos only.
- Techniques cost Ki meter. Each technique has its own key (Q, R, F). The super is Q + R.
- Keyboard-and-mouse first. Controllers come after beta.
- Health bars. Ring-outs only on some stages.
- Cel-shaded art. Animations come from Mixamo and store packs.
- Beta modes: **Tournament Run** (the roguelite hook, replacing Arcade), Versus vs AI, Training, Options. Jason is trying the run on the understanding it can be dropped, so keep it fully separate from combat (GDD §8.1).
- Developer time is about 20 hours a week.
- **Original IP only.** No characters, names, moves or art from existing franchises.

## Hard technical constraints
1. The gameplay sim runs at a fixed 60 ticks per second, separate from rendering.
2. No Godot physics or Area3D signals in gameplay. Collision is custom capsule and sphere math.
3. Integer units (millimetres) for positions and velocities.
4. The whole game state can be saved, loaded and hashed every tick. RNG is seeded and lives in that state.
5. Fighters are driven only through an input struct per tick. The AI produces the same struct a player does.
6. Hitboxes are authored per tick in move data (a Resource or JSON). They are never read from bones.
7. Upgrades reach combat only through `FighterModifiers` at match start and a fixed set of sim event hooks.

## Suggested architecture
- `sim/`: pure logic. `GameState`, `FighterState`, `MoveData`, `collision.gd`, `step(state, inputs) -> state`
- `input/`: keyboard-and-mouse to `InputFrame`, an 8-tick buffer, `AIController` (outputs `InputFrame`)
- `view/`: fighter scenes, AnimationPlayer driven by sim state, camera, VFX, HUD
- `run/`: Tournament Run only. Bracket, seed, upgrade offers, building the match config. The sim must not import this.
- `data/`: moves, fighter definitions, upgrades
- `tools/`: replay recorder, hash test, debug hitbox overlay

## Unresolved questions
- **Roster size at beta:** Jason said 8, and the Director recommends 4 at beta with 8 after beta. *Needs Jason's decision.*
- The title is confirmed as **Kime**. The setting and fighter names are still placeholders.
- Are Ki charging (hold C) and the exact control layout approved? Both are proposed.
- The Tournament Run rules (5 fights, best-of-3, no damage carry-over, opponent upgrades) are proposed.
- Are the frame-data and damage numbers just starting values to tune? *Assumed yes.*

## Recommended next step
Next planned experiment (branch `exp/kime-focus-roguelike`, starting with Phase 1):
- **Kime Focus & 3-Act Roguelike Tournament:** tracked in GitHub issue `#3` (`jmoorer/kime`, labelled `ready-for-agent`).
  - Phase 1: 3-pip Focus meter + Kime Prime (`C`) / Guard Shatter (replaces 5-bar DBZ charge meter; does not lean on ring-outs).
  - Phase 2: Build-defining Martial Principles, Pre-Fight Vows, expanded dedicated Style Theft.
  - Phase 3: 3-Act structure (1-round Qualifiers → alive 8-fighter bracket → Final boss twist) + branching Downtime Nodes + profile split.

Earlier plans (still in repo for reference):
- [fight-feel plan](superpowers/plans/2026-11-30-fight-feel.md) (spec: [fight feel](superpowers/specs/2026-11-30-fight-feel-design.md)) — M1–M3 code gaps are already closed.
- [technique pool](superpowers/plans/2026-11-30-technique-pool.md) — waits for M4; recheck against current `run/` and Phase 2 Style Theft before starting.
