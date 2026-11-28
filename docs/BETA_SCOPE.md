# BETA_SCOPE — Kime

Beta = a free web build (GitHub Pages or itch.io) that a stranger can play from start to finish and enjoy, using keyboard and mouse.

## Feature buckets

### Prototype (proves the fun)
- Fixed-tick deterministic sim, input buffer (8 ticks), replay and hash test
- Movement, dash, jump, double jump, air dash, locked-on camera
- Light string, heavy, launcher, air attacks, block, dodge and perfect dodge, throw
- Hit-stop, hitstun, knockdown, combo scaling, juggle limit
- Ki meter and 1 technique per fighter
- 2 fighters (they may share placeholder models), 1 ring-out stage on greybox art
- Basic AI (Normal), a debug hitbox view

### Beta (a cohesive experience)
- **4 fighters**, each with 3 techniques and a super *(the 8-fighter target is disputed, see the open question)*
- **3 stages:** Tournament Ring (ring-out), Temple Courtyard (walls), one themed stage
- **Tournament Run** (roguelite, 5 fights, about 24 upgrades), Versus vs AI, Training, Options with key rebinding
- AI at Easy, Normal and Hard
- Cel-shaded final art, VFX, SFX, music, full UI
- Title, character-select and results screens, plus a "How to play" controls page
- A web build that loads in under 20 seconds on broadband and runs at a steady 60 fps on a mid-range laptop in Chrome, Firefox and Edge

### Post-beta
- Online PvP with rollback netcode
- Fighters 5 to 8
- Local versus and controller support
- Desktop builds and Steam
- Story mode, costumes and alternate colours, more stages
- Run meta progression (unlocks), daily seeds, learning techniques during a run, more upgrades

### Cut (not worth the cost)
- A free flight mode
- Destructible stage geometry
- Transformations and power-up forms
- 2v2 or tag battles
- A guard-break meter (throws handle anti-turtling)
- Character creator

## Content list (beta)
| Item | Count | Notes |
|---|---|---|
| Fighters | 4 | Shared skeleton, about 45 to 60 animation clips each |
| Techniques | 12 plus 4 supers | |
| Stages | 3 | One ring-out stage, one walled stage, one either |
| Run upgrades | about 24 | 16 general plus 2 per fighter. Mostly number and hook changes, no new animation |
| Music tracks | 4 | Menu plus 3 stages |
| SFX | about 60 | Impacts, whooshes, Ki, UI, voices |

## Polish bar
- Every hit has hit-stop, a spark, a sound and camera shake that scales with its strength.
- No move feels unreadable. Testers can name what hit them.
- Input-to-visible-response is 3 ticks or less, before network latency.

## Testing
- An automated determinism test: replaying the same inputs gives an identical state hash after 10,000 ticks.
- 10 or more external playtesters, each playing at least 3 Tournament Runs, with feedback logged.
- Browser matrix: Chrome, Firefox and Edge on Windows, plus Chrome on macOS. Safari is best-effort.

## Beta release criteria
1. All Beta-bucket features are complete, with no crash or soft-lock bugs open.
2. A Tournament Run can be won with all 4 fighters, and no upgrade combination breaks the game. That means no infinite combos and no zero-cost loops.
3. The browser performance target above is met.
4. At least 70% of playtesters say they'd play another match.
5. At least 60% of playtesters start a second run without being prompted. This tests whether the hook works.
