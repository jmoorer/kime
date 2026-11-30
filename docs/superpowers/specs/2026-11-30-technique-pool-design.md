# Technique pool design (piece B, builds in M4)

Status: confirmed in chat 2026-11-30, together with its plan. Numbers are starting values to tune. Base design stays in `docs/GDD.md`. Do not start before the M2 fun gate passes.

## Intent
More technique variety than beams. Inspiration is the range found in shonen series such as Naruto and Yu Yu Hakusho: substitutions, binds, traps, rushes. Mechanics may be inspired by them; names, moves and looks must be original.

## Goals
- A pool of 10 new techniques, learned during a Tournament Run.
- Every fighter has at least one ki attack in a run.
- Opponents use learned techniques too.

## Non-goals
Versus loadouts, a fourth technique key, new supers, decoy clones, new fighters, meta-progression, new animation downloads.

## Anti-goals
- Zero-cost loops or infinite combos (beta release criterion 2).
- A run that can leave a fighter with no ki attack.
- Run logic leaking into the sim: loadouts enter only through `FighterModifiers` (HANDOFF rule 7).

## Constraints
Same hard rules as piece A. `run/` stays deletable. `Moves.TABLE` is append-only.

## Approaches (where the pool lives)
1. More techniques per fighter. Breaks the 3-plus-super cap and needs more keys.
2. Shared pool, equip 3 anywhere. Most variety, needs a loadout screen and far more balancing, fighters feel alike.
3. **Learned during Tournament Run (picked).** Versus kits stay fixed and the upgrade screen is reused. Pulls "learning techniques during a run" from post-beta into M4.

## Decisions

### Run rules
- **Ki attack at run start (approved):** a fighter whose kit has no ki attack picks Needle Shot or Spirit Fan before fight 1, and which of Q, R, F it replaces. No upgrade cost. Ren skips this. Today only Mei needs it; Bo will when added.
- On half of upgrade screens, the third card is a technique. Taking it uses that pick. The player then chooses Q, R or F to replace. Lasts until the run ends.
- Supers never change. The offered technique is never one already in the kit.
- The slot holding your only ki attack accepts only another ki attack.
- Opponents: a fighter with no ki attack gets a random starter in every fight. In fights 3, 4 and 5 the opponent also carries one learned technique. The pre-fight screen lists them.
- Seeded like all other run randomness.

### The pool (Ki cost comes with the move)

| Technique | Ki | What it does | Build cost |
|---|---|---|---|
| Needle Shot ★ | 1 | Fast thin shot, 60 damage | Existing flags |
| Spirit Fan ★ | 2 | Three orbs in a spread, chargeable, 55 each | Existing flags + spread |
| Phantom Strike | 1 | Teleport behind and hit | Existing flags |
| Gale Rush | 2 | Four-hit rush with a knockdown finisher | Existing flags |
| Sky Hammer | 1 | Air dive | Existing flags |
| Mirror Parry | 1 | Catch a strike, appear behind the attacker. Fails against throws, shots and supers | New logic |
| Shadow Bind | 1 | Weak shot that holds the rival for 70 ticks. No hold if they are already in a combo | New logic |
| Hunting Wisp ★ | 2 | Slow orb that steers toward the rival | New projectile behaviour |
| Lantern Mine | 1 | Placed trap, arms after 30 ticks, launches. One per owner | New projectile behaviour |
| Thief's Palm | 1 | Strike that steals up to 60 Ki | New logic |

★ counts as a ki attack, as does Palm Burst.

### Animation and AI
- Pool moves reuse already baked clips, with entries for both bodies.
- The AI chooses a technique by its role (zone, approach, anti-air, and so on), not by which fighter it is.

## Left to the builder
Clip choices and time windows, card layout, AI weights, tuning numbers after tests.

## Needs a human
Which techniques are fun, balance, and whether technique cards crowd out upgrades.
