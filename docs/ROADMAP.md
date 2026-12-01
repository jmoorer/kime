# ROADMAP — Kime

Budget: about **20 hours a week**, solo, with AI help on code. **[C]** The week counts below are estimates **[P]**. Animation, not code, is the main schedule risk.
Total to beta is about **51 weeks, roughly 12 months** (Tournament Run adds about 3 weeks). Every milestone ends with a playable web build.
The fight-feel step and the technique pool (both added 2026-11-30) add a rough **6–11 weeks** to that total. The week numbers in the headings below do not include them.

## M1: Core mechanic prototype (weeks 1–6)
**Goal:** prove the combat runs on a deterministic tick and that hitting things feels good.
- Godot 4 project with the Compatibility renderer and a single-threaded web export running on GitHub Pages
- Sim core: fixed 60 tick loop, integer math, state serialize and hash, input buffer
- Locked-on camera, WASD movement, dash, jump
- Light string, heavy, block, a hit reaction and a KO, using one Mixamo model for both fighters
- Data-driven move format with per-tick hitboxes, plus a debug hitbox view
- **Done when:** the web build runs at 60 fps, the replay hash test passes over 10,000 ticks, and a 2-player hotseat test on one keyboard feels punchy.

## Fight feel (before the M2 gate, about 2–3 weeks)
Added 2026-11-30, from the Serpent X prototype. Spec: [fight feel](superpowers/specs/2026-11-30-fight-feel-design.md). Plan: [tasks](superpowers/plans/2026-11-30-fight-feel.md).
- [x] 18 m ring, longer and stronger charged Palm Burst with effects, four directional throws
- **Done when:** the plan's tests pass and the web build holds 60 fps. The M2 playtest gate then runs on this build.

## M2: Playable core loop (weeks 7–12)
**Goal:** the full exchange loop is fun with grey boxes.
- Dodge and perfect dodge, throw and throw tech, launcher, air combos, spike, juggle limit, combo scaling
- Ki meter with charging, and 1 technique per fighter
- Rounds, timer, ring-out on the greybox ring
- Basic AI at Normal
- **Done when:** 5 playtesters play 10 rounds each vs AI and at least 3 of them want to keep playing. **Kill or iterate gate:** if it isn't fun yet, iterate here before any art work.

## M3: Vertical slice (weeks 13–22)
**Goal:** a short taste at beta quality.
- Ren and Mei with full kits and supers
- Tournament Ring at final art, with the cel-shade shader and outlines
- VFX, SFX, hit-stop, camera shake, super cinematics
- HUD, character select, results screen
- AI at Easy, Normal and Hard
- `FighterModifiers` struct and sim event hooks (empty by default), so upgrades can plug in later without touching combat code
- **Done when:** a stranger can open the URL, pick a fighter and finish a best-of-3 vs AI without being told anything, and it looks like the finished game.

## M4: Feature and content completion (weeks 23–41)
- Bo and Odo with full kits (about 6 weeks each, mostly animation)
- Temple Courtyard and the third stage, plus walls and wall splats
- **Tournament Run** (about 3 to 4 weeks): `run/` module, seeded bracket, Training upgrade screen, about 24 upgrades, opponent upgrades, results and best-run record
- **Pivot checkpoint:** after 5 or more playtesters try runs, decide to keep it or fall back to a plain 5-fight Arcade ladder (2 to 3 days)
- Training mode, Options with rebinding, "How to play"
- **Technique pool** (about 4–8 weeks, added 2026-11-30): 10 techniques learned during a Tournament Run, plus a free starting ki attack. Starts only after the M2 gate. [Spec](superpowers/specs/2026-11-30-technique-pool-design.md), [plan](superpowers/plans/2026-11-30-technique-pool.md). If the pivot checkpoint drops the run, the pool has no home: decide then.
- **Opponent choice** (idea, parked 2026-11-30, not sized): Hades-style doors before fights 1 to 4. Pick between a safe opponent and a harder one that pays a better reward, such as a guaranteed rare scroll. Revisit after the technique pool, since doors could also offer techniques. Open question: does "harder" mean extra visible opponent scrolls (leaning this way), a higher AI step, or both? The Final stays fixed.
- Music and the full SFX pass
- **Done when:** everything in the Beta bucket exists, even if it's rough.

## M5: Polish and playtesting (weeks 42–49)
- Balance passes, including checks for broken upgrade stacks, plus AI tuning and readability fixes
- Web performance and load-time optimization, plus the browser matrix
- 10 or more external playtesters, with bugs fixed
- **Done when:** the beta release criteria in BETA_SCOPE.md are met, except the release itself.

## M6: Beta release (weeks 50–51)
- Publish on itch.io and GitHub Pages, with a feedback form and a short trailer or GIFs
- **Done when:** it's public and the feedback is being collected.

## Dependencies
- The sim core (M1) blocks everything else. Don't start art before M2 passes its gate.
- The shared skeleton and retargeting pipeline (set up in M1 to M2) block every fighter.
- The move-data format must be stable before M3, because 4 fighters' worth of data depend on it.

## Top risks
| Risk | Mitigation |
|---|---|
| Missing aerial and hit-reaction clips in Mixamo and store packs | Budget Blender clip editing early, and reuse shared hit reactions across fighters |
| Web performance in 3D | Compatibility renderer, low-poly models, baked lighting, profiling from M1 |
| Determinism drift | Integer math, a hash test in CI, never read Godot physics |
| Upgrade combos breaking balance | Stack caps, a debug option to give any upgrade, and a balance pass in M5 |
| Scope creep from "one more technique" | 3 techniques and 1 super per fighter is a hard cap until after beta |
