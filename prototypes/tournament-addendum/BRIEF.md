# Tournament addendum experiment

Source: "Roguelite Martial Arts Tournament" design addendum v0.1 (pasted 2026-12-03).
Branch: `claude/gameplay-adendum-experiment-2db28d`, built on main 93e903b. Throwaway: a keep means a planned rewrite into main, not a merge of this branch.

Most of the addendum already exists: a 5-fight seeded run, pick 1 of 3 scrolls, opponent scrolls shown before the fight, and a best-run save (`run/`). This experiment adds only the parts that are new.

QUESTION:   Can opponents built from 2 stock bodies, generated palettes, a kit, an AI personality,
            visible scrolls and a name and title feel like different contestants, so that character
            art can wait?
CORE VERB:  Fight a generated contestant, then guess their personality before it is revealed.
THROWAWAY:  yes. Code stays small and keeps the sim rules (no physics, integer math, AI drives inputs).
TIMEBOX:    3 parts, each playable on its own. Stop after any part if the answer is already clear.
KEEP IF:    The player can tell at least 4 of 5 run opponents apart by look and behaviour,
            guesses most personalities before the reveal, and does not call it "the same bot five times".
KILL IF:    Opponents only differ by palette. That would mean silhouette is the real limit, and
            the art budget should go to a few bespoke rivals instead of a generator.
RESULT:     (after playtest)

## Parts

1. **Generator and bracket.** A seed makes each contestant: kit, body, palette, AI personality
   (balanced, aggressive, defensive, evasive, opportunist), scrolls, name and title. The run shows an
   8-person bracket (quarterfinal on) after two qualifier fights. The pre-fight screen shows the look,
   style and scrolls. The personality is revealed after the fight, so the player can check their guess.
2. **More kits.** Two new styles from the addendum, built from existing clips and mostly move data:
   Grappler (armor, command grab, stomp) and Counterfighter (parry stance that punishes).
   Style-specific animation was out of scope here; the fighting style pass below adds it.
3. **Attrition.** Damage partly carries between fights, and one prep action is picked between fights:
   recover, train (an extra scroll) or scout (see the personality early). GDD 8.1 chose no carry-over
   so run fights match Versus. This part tests whether that choice holds.

## Not in scope
Bo, Odo and the Quaternius skins on other branches. Body scaling (sim hurtboxes do not scale, so a
bigger-looking fighter would mislead). Named rivals with history, meta progression, multiplayer.

## Built (2026-12-03)
- **Part 1:** `run/tournament.gd` generates contestants. `input/ai_controller.gd` has 5 personalities
  as weight multipliers (BALANCED is unchanged from before). The bracket, the guess page and the
  "Rivals read" tally are in `view/main.gd`. The pre-fight page shows you against your next rival
  behind it.
- **Part 2:** Goro (Grappler) and Sora (Counterfighter) are in `sim/moves.gd`, using existing clips.
  The sim gains move armor, command grabs and a counter stance.
- **Part 3:** wounds are half the health lost and lower max health for the next fight (capped at 600).
  Between fights you pick Rest (wounds ÷ 4), Train (+1 scroll pick) or Scout (personality shown, no guess).

Self-check, AI vs AI at Normal, per minute: Aggressive leads attacks (54 vs 41 balanced), Defensive
leads blocks (18 vs 7), Evasive leads dodges (9 vs 0), Opportunist leads throws (4 vs 2). Kit round
robin: each kit wins 8 to 10 of 18 (a small sample; see the Ki bar section for a larger rerun).

Personality chances are capped (defend, dodge and throw-break at 90%, idling at 60%), so no
personality turns into an idle bot at Easy or a wall at Hard. Against Balanced on Hard, no
personality won more than 3 of 4. Wounds show as a dark, locked part of your health bar.

Known limits: personalities blur at Hard (Semifinal and Final), where the base AI already attacks
almost every tick: Aggressive attacks no more than Balanced and only blocks less. Goro and Sora reuse
stock clips, so the stomp and the parry read weakly.

## How to playtest
Run `godot --path .` or serve `build/web` (the `kime-web` launch config). Play at least 2 Tournament
Runs and write down the following:
1. Before each guess, could you name how the rival fought? What gave it away (look, kit, behaviour)?
2. The "Rivals read: X of Y" line at the end of the run.
3. Did any two opponents feel like the same bot?
4. Did wounds and the Rest, Train or Scout pick change how you played, or was it always Rest?

## Learn by watching and ki tricks (added 2026-12-03)
Source: the shonen research (`research/Shonen tournament arc techniques.md`, rows DB-002, DB-007,
DB-012, DB-013, DB-016, DB-018, DB-021). The aim is early-tournament ki: short, costly tricks tied to
the body. Beams stay out except as supers.
- Every rival carries one signature technique in Q, R or F: Flash, Afterimage Bait, Counter Shot or
  Earth Stomp.
- If a rival uses a technique 2 times in a fight, it can show up as the third card on the scroll
  screen. Taking it uses that pick. You then choose Q, R or F to replace for the rest of the run.
  The super never changes.
- Kit changes: Palm Burst fired off the ring kicks Ren back toward it. Goro's Kiai Shout replaces
  Earth Stomp: a big push, no damage, and it wipes out nearby shots. Sora's Still Water sends shots back.
- Move lists for you and the rival are on the pause menu and behind "Move lists" on the pre-fight page.

The AI presses keys by kit, so a rival's signature technique fires whenever it would have used that slot.

## Ki attacks for all, Weighted Gi, rivals learn (added 2026-12-03)
- **Every fighter keeps a ki attack.** Moves carry a `ki_attack` flag: Palm Burst, Kiai Shout,
  Counter Shot and the new Ember Palm (`pool_palm`: point-blank palm blast, 1 Ki, knocks down, no shot).
  Mei and Sora pick Counter Shot or Ember Palm before fight 1, and which of Q, R or F it replaces.
  The slot that holds your only ki attack takes only another ki attack (`Tournament.can_learn`); the
  learn page shows that slot as locked. Rivals with no ki attack get a seeded starter, and a rival's
  signature never lands on its only ki attack. Ember Palm is also in the signature pool.
- **Weighted Gi** (rare scroll): round 1 walk and dash 20% slower, Ki gain 50% faster (every source:
  charge, hits, blocks, perfect dodges). From round 2, walk and dash 15% faster. New
  `FighterModifiers` fields `round1_move_pct`, `later_move_pct`, `round1_ki_gain_pct` are added
  percents; the sim reads them by `round_num`, so replays stay deterministic.
- **Rivals learn.** From the Quarterfinal (fights 3 to 5), the rival also carries one technique from
  the pool, in a free slot that is never its signature or a ki attack. Move lists tag each slot as
  starter, signature or learned, and mark ki attacks.

Open questions for the playtest: is Ember Palm or Counter Shot the usual pick, and does Weighted Gi
feel like a real trade or a free scroll? Rivals carry up to 3 non-kit techniques by the Final, so
they may stop reading as their style. The AI fires a learned Ember Palm only within 1.5 m and picks it as a close-range
option; kit moves are untouched, so Versus AI plays as before.

## Longer Ki bar (added 2026-12-03)
Modelled on Budokai and FighterZ, where a long bar works because costs are spread out. The bar has
5 segments (was 3) in every mode, Versus included. Techniques still cost 1 or 2 and supers now cost 4,
so a full bar is a choice: one super, or two or three tricks. Deep Well (common scroll, stacks twice)
adds a segment, up to 7. `FighterModifiers.max_ki_bonus` and `Sim.max_ki` carry it. Ki gain is
unchanged, so a super takes about a third longer to save for. Playtest: does Ki still feel scarce, and
do players ever spend down instead of saving for the super?

Kit round robin, `tools/kit_robin.gd` (AI vs AI, Normal, Balanced, 150 matches per kit). The old bar
was run in the same build by capping Ki at 300 and setting super costs back to 300:

| Kit | Old bar: wins | New bar: wins | Old: supers per match | New: supers per match |
|---|---|---|---|---|
| Ren | 49% | 54% | 0.54 | 0.15 |
| Mei | 46% | 48% | 1.18 | 0.59 |
| Goro | 54% | 45% | 1.07 | 0.58 |
| Sora | 49% | 52% | 0.94 | 0.41 |

Every kit stays within 45% to 55% on both bars. With 150 matches each, a gap under about 10 points
is noise, so the Goro drop (54% to 45%) is borderline. The clear change is supers: about half as many,
and Ren almost never reaches 4 segments because the AI spends Ki on Palm Burst. Average match length
did not move (112 s vs 113 s). The 18-match sample above was noise: the old bar alone gave 6 to 12 wins.

AI saving: on reaching 2 segments the AI rolls once to save for the super (30%, 60%, 70% by
difficulty; Aggressive half as often, Defensive 40% more). While saving it drops technique presses
until the super is affordable, then supers as before. Rerun at Normal, Balanced, 150 matches per kit:
Ren 48% (0.75 supers per match), Mei 52% (1.10), Goro 44% (1.21), Sora 55% (1.08), matches 112 s.
Supers are back to the old bar's rate. Goro came out at 44% to 45% in both new-bar runs against 54%
on the old bar, so the new bar may cost the Grappler a little; watch it in play before tuning.

## Fighting style pass (added 2026-12-04)
Each kit now fights in a real martial art, from Mixamo clips already downloaded:

| Kit | Style | Stats (walk, dash, health, knockback taken) | Own normals | Idle |
|---|---|---|---|---|
| Ren | Karate | 64, 150, 1000, 100% | shared frame data; snap kick, reverse punch, thrust kick clips | tai chi to open stance |
| Mei | Capoeira | 71, 150, 1000, 100% | shared frame data; bencao, chapa, martelo, meia lua, chapa giratoria clips | capoeira ginga |
| Goro | Wrestling, Muay Thai clinch | 56, 130, 1050, 90% | slower elbows and knees, body kick, double-leg shoot (forward heavy) | MMA idle |
| Sora | Boxing | 68, 160, 950, 100% | fast jab, cross, hook, rear hook, uppercut launcher, tracking body hook | bouncing guard |

- Kiai Shout plays the charge clip, Still Water an inward block, and its answer a twist-and-kick (Rockin' Shackle).
- AI: `AIController.STYLES` multiplies weights per kit like a personality does. Goro walks in, shoots and
  throws. Sora backs off, slips, parries more and punishes. Ren and Mei are unchanged.
- Contact times come from a bone probe (the striking limb's furthest-forward frame). It reproduced the
  hand-tuned times of 8 existing clips within one frame. Pose sheets could not be eyeballed: a background
  Godot window stops redrawing on macOS.
- Downloaded later on 2026-12-04 and wired in:
  - Mei: walks in with the ginga, dodges back with an esquiva, right with a macaco, left with a ginga
    side step. Flicker plays the au cartwheel.
  - Sora: boxing lead hook (l3), back hook (heavy), rear hook (forward heavy), lead uppercut (Low Tide),
    cross (Riposte), punch combo (super), and a boxing pivot for the left dodge.
  - Goro: Giant Swing plays the Hell Slammer pair (attacker and victim).
  - Ren: the launcher is a double front snap kick.
  - Timings come from the same bone probe. The slam window (4.5 to 5.7 s of a 7.6 s clip) was picked
    from the victim's head height and is the least certain.

Kit round robin after the pass (Normal, Balanced, 150 matches per kit): Ren 38%, Mei 42%, Goro 79%,
Sora 40%, matches 111 s. Goro beat every kit about 40 to 10 head to head. Toned down in three steps
(150 matches per kit each): no armor on the shoot (Goro 65%), health 1050 and knockback taken 90% (60%),
lights 34 and knee 38 damage (55%). Final: Ren 48%, Mei 47%, Goro 55%, Sora 49%, matches 114 s. All
within noise of each other. Armor on the shoot was the main cause.

Playtest: can you name each fighter's style from how it moves, before reading the move list? Does Goro's
shoot feel strong or oppressive? Does Sora read as a counter-puncher at Normal and Hard?
