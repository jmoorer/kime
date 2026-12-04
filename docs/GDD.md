# GDD — Kime

> Status legend: **[C]** confirmed by Jason · **[P]** proposal, not yet confirmed · **[A]** assumption.
> **Title: Kime** [C]. Kime is the karate term for total focus at the instant a strike lands.
> Original IP. The feel is inspired by early tournament-era martial-arts anime, but no existing characters, names, moves or art may be used.

## 1. Vision

**Elevator pitch:** A fast, readable 3D third-person 1v1 martial-arts fighter. Grounded kung-fu exchanges explode into air combos, afterimage dodges and one flashy, stage-cratering super, all fought on raised tournament rings where knocking someone out of the ring is just as good as a KO.

**Player fantasy:** You're a prodigy fighting in a martial-arts tournament. You win by outreading your opponent, not by levelling cities.

**Hook:** **Tournament Run**, a roguelite bracket mode. Fight your way through a tournament, pick a training upgrade after every win, and one loss ends the run. It's the main single-player mode. **[C: trying it, with the option to drop it]**

**Target:** Players of anime fighters and platform fighters like Smash, on PC, using keyboard and mouse. **[C]**
**Platform for beta:** web build (Godot 4 HTML5), hosted on GitHub Pages or itch.io. **[C]**
**Engine:** Godot 4, using GDScript. **[C]** C# web export isn't reliable, so stay in GDScript.

## 2. Design pillars

1. **Speed and readability.** Every exchange is fast, but you can always see why you got hit.
2. **Martial arts first, techniques second.** Basic strikes, blocks and dodges decide most rounds. Techniques are spice paid for with Ki, not spam.
3. **Wild, not destructive.** Techniques are flashy and strange: afterimages, stretch strikes, teleports, beams. Damage to the world stops at a crater or a cracked tile.
4. **Easy to learn, deep to master.** There are 4 core actions plus 3 technique keys, and depth comes from direction modifiers, cancels and reads.

## 3. Core gameplay loop

**Moment to moment (one exchange):** **[P]**
1. **Neutral.** Circle, dash and jockey for range while the camera stays locked onto the opponent.
2. **Open up.** Win the counter triangle. Strikes beat throws, throws beat blocks, and blocks beat strikes. A dodge beats a strike, but a delayed or tracking attack catches the dodge.
3. **Convert.** A ground string leads into a launcher, then an air combo, then a spike or a knockback.
4. **Spend.** Landed hits, blocks and perfect dodges build Ki, which you spend on techniques.
5. **Reset** to neutral.

**Match:** best of 3 rounds, 99-second timer. **[P]**
**Session (about 15 to 20 min):** a Tournament Run of 5 fights with upgrades in between (§8.1). Versus vs AI and Training are the alternatives. **[C]**

## 4. Controls (keyboard and mouse) **[C: one key per technique, KBM-first] [P: exact layout]**

| Input | Action |
|---|---|
| WASD | Move relative to the opponent. W approaches, S retreats, A and D circle-strafe |
| Double-tap a direction | Dash |
| Left mouse | Light attack |
| Right mouse | Heavy attack |
| Direction + attack | Move variant, see §5.2 |
| Space | Jump. Space again in the air for a double jump |
| Space in the air + direction | Air dash, one per airtime |
| Left Shift (hold) | Block |
| Left Shift + direction tap | Dodge in that direction |
| E | Throw |
| Q / R / F | Technique 1 / 2 / 3 |
| Q + R together | Super, costs 4 Ki |
| C (hold) | Charge Ki **[P]** |
| Esc | Pause |

All keys are rebindable. The camera is always locked on, so the mouse is only used for its buttons. Controller support comes after beta.

## 5. Mechanics and rules

All timing is in **ticks at a fixed 60 ticks per second**. Numbers are starting values to tune. **[P]**

### 5.1 Health, damage, rounds
- Health is 1000. A round ends at 0 health, on a ring-out, or when the timer runs out (the higher health percentage wins, and a tie is a draw that both players win).
- **Combo damage scaling:** starting from the 4th hit, each hit does 90% of the previous multiplier, down to a minimum of 30%.
- Chip damage on block: 0 from normal attacks, 10% from techniques. You cannot be KO'd by chip damage.

### 5.2 Normal attacks (every fighter has the same layout)
| Move | Startup / Active / Recovery | Damage | Notes |
|---|---|---|---|
| Light ×3 string | 6 / 3 / 10 | 30 each | Each hit can cancel into the next light, a heavy, or a technique |
| Heavy | 14 / 4 / 20 | 70 | Can cancel into a technique on hit |
| W + Heavy | 18 / 4 / 24 | 80 | Strong knockback, the main ring-out tool |
| S + Heavy (launcher) | 12 / 4 / 22 | 50 | Launches the opponent. Holding Space follows them up |
| A/D + Heavy | 16 / 5 / 20 | 60 | Wide sweep that tracks and catches dodges |
| Air light ×2 | 5 / 3 / 8 | 25 | |
| Air heavy | 10 / 4 / 14 | 55 | |
| Air S + Heavy (spike) | 14 / 4 / 18 | 60 | Ground bounce, once per combo |
| Throw (E, any direction) | 5 / 2 / 25 on a miss | see below | Beats block. Throw tech window is 10 ticks: press E as well to break it |

**Directional throws** (same layout for every fighter). The direction is read when the throw starts. One E press breaks any of them.

| Input | Throw | Damage | Result |
|---|---|---|---|
| E | Shoulder toss | 120 | Over the shoulder, switches sides |
| W + E | Forward hurl | 100 | Long knockback, ring-out tool |
| S + E | Slam | 150 | Straight down, stays close |
| A + E / D + E | Side swing left / right | 110 | Tossed to that side. No auto-aim |

### 5.3 Defense
- **Block:** hold Shift. Blocks all strikes from the front 180°. Moving while blocking walks at 50% speed. Blockstun is 8 ticks for lights and 12 for heavies. Throws beat block.
- **Dodge:** Shift + a direction tap. Lasts 20 ticks, invulnerable on ticks 3 to 14, 6 ticks of recovery.
  - **Perfect dodge:** if an attack would have hit you during ticks 3 to 8, you gain +50 Ki and can cancel the recovery into any action. An afterimage VFX shows it happened.
  - **Anti-spam:** a third dodge within 60 ticks has no invulnerability.
- **Air recovery:** when hitstun ends in the air, press Space to recover upright. You can't recover during the hitstun of the first 2 hits of a juggle.
- **Wake-up:** after a knockdown, you're invulnerable for 30 ticks and can choose to roll or stand up.

### 5.4 Air combat (Smash-style, no flight mode) **[C]**
- Jump height is about 2.5 m, and the double jump about 2 m. One air dash per airtime, covering about 4 m in 12 ticks.
- **Juggle limit:** every move has juggle points and a combo has 10. When they run out, the opponent falls out of the combo. Gravity on the juggled fighter rises 5% per hit.
- Spikes cause one ground bounce per combo, then a knockdown.

### 5.5 Ki meter **[C: techniques cost meter] [P: numbers]**
- 5 segments of 100 each, 500 maximum (tournament addendum experiment; was 3). The Deep Well run scroll adds a segment, up to 7. Starts each match at 0 and carries over between rounds.
- **Gain:** landing a light +8, landing a heavy +15, blocking a hit +5, taking damage +10% of the damage, a perfect dodge +50, charging (holding C) +1 segment every 90 ticks. You can't block or move while charging.
- **Costs:** a 1-segment utility technique, a 2-segment signature technique, a 4-segment super.

### 5.6 Techniques
- Each fighter has **3 techniques (Q/R/F) and 1 super.** Their costs vary by fighter.
- Techniques can be cancelled out of any hit, as long as you have enough Ki.
- **Charged ki:** holding a chargeable technique's key delays its release. Palm Burst holds up to 60 ticks for up to +80% damage (130 → 234), and the orb grows and flies faster. A hit during the charge cancels it, and the Ki stays spent.
- **Super:** a 30-tick flash freezes the whole sim except for the attacker's startup. Then comes a short cinematic camera of at most 2 seconds, and the super is fully blockable if the opponent blocked before the flash. Supers can scorch or crater the ground decal, but there is no stage geometry damage.

### 5.7 Ring-out **[C: selected stages only]**
- Ring-out stages have a raised ring with a marked edge. **Touching the ground outside the ring loses the round immediately.**
- The Tournament Ring is 18 m a side.
- A fighter knocked past the edge while airborne can still double jump or air dash back. This recovery play is the Smash influence.
- Stages without ring-outs have walls. A fighter knocked into a wall bounces once (wall splat), which opens a short combo extension.

### 5.8 Camera
- An over-the-shoulder camera locked onto the opponent. It keeps both fighters in frame and pulls back with distance.
- If the fighters swap sides, the camera swings smoothly around over 15 ticks. Movement controls don't change while it swings, so they never flip mid-input.

## 6. Roster **[C: 4 at start] [Disputed: 8 at beta vs the recommended 4 at beta, 8 after beta]**

All names are placeholders. All fighters share one humanoid Mixamo-compatible skeleton. The heavy fighter uses a scaled version of it.

| Fighter | Archetype | Q (1 Ki) | R (2 Ki) | F (cost) | Super (4 Ki) |
|---|---|---|---|---|---|
| **Ren** | All-rounder | Afterimage Step: short teleport dodge | Palm Burst: chargeable ki blast | Rising Fang: anti-air uppercut (1) | Hundred Fist Rush |
| **Mei** | Speed and rushdown | Flicker: teleports behind the opponent | Mirror Rush: multi-image dash strike | Needle Dive: air dive kick (1) | Thousand Image Barrage |
| **Bo** | Heavy grappler | Iron Body: armor through one hit (1) | Quake Stomp: ground shockwave | Giant Swing: command throw (2) | Mountain Drop: leap and crater slam |
| **Odo** | Zoner and trickster | Stretch Strike: long-reach limb strike | Spirit Orb: slow homing orb | Flash Burst: screen flash that stuns at close range (2) | Spirit Cannon: beam |

Fighters 5 to 8 come after beta, unless Jason decides otherwise.

**Fighting styles (2026-12-04, on top of the tournament addendum experiment).** Each fighter fights in a
real martial art, built from stock Mixamo clips: Ren Karate, Mei Capoeira, Goro Wrestling with Muay Thai
clinch strikes, Sora Boxing. The style sets the stance, the normals' clips and frame data
(`Moves.NORMALS`, read through `Moves.normal`), the kit's stats (`Sim.WALK_SPEED`, `DASH_SPEED`,
`BASE_HEALTH`, `KB_TAKEN_PCT`) and the AI's leanings (`AIController.STYLES`). The custom part of a fighter
is its look, name, personality, techniques and super. Bespoke animation goes to signature moves only.
New fighters come from studying another style (Judo, Tai Chi or Aikido, Taekwondo, Muay Thai, Kung fu).

## 7. AI
- The AI drives fighters through **the same input interface as a player**, so the sim never knows whether a human or the AI is playing. Rollback netcode needs this later.
- It uses a utility and state-based design that reads range, Ki, health and the opponent's state, with a per-difficulty reaction delay in ticks: Easy 24, Normal 14, Hard 8.
- Easy never blocks low-commitment pressure, and Hard punishes unsafe moves on block.
- The AI uses whatever upgrades it's given automatically through `FighterModifiers`, so it doesn't need run-specific logic.

## 8. Modes (beta) **[C]**
- **Tournament Run:** the main mode, described in §8.1. It replaces Arcade.
- **Versus vs AI:** pick a fighter, stage and difficulty. No upgrades.
- **Training:** dummy settings (stand, block, jump, dodge, CPU), hitbox view, frame-data readout, Ki refill.
- **Options:** key rebinding, volume, graphics quality.

### 8.1 Tournament Run **[P: all rules below]**

**Structure:** a bracket of 5 fights: Preliminary 1, Preliminary 2, Quarterfinal, Semifinal, Final. Each fight is a normal best-of-3 match. **Losing a fight ends the run.** There's no damage carry-over between fights. That keeps fights identical to Versus, which is what makes the mode cheap to drop.

**Between fights:** a "Training" screen offers **3 random upgrades, and you pick 1.** After the Semifinal you pick 2.

**Upgrades ("Scrolls"):** about **24 for beta.** Sixteen are general, and each fighter has 2 of their own (8). They come in 2 rarities, common and rare. Rares appear about 20% of the time. Most can stack up to 2 times.

| Category | Examples |
|---|---|
| Offense | Heavy attacks +15% damage. Light strings get a 4th hit. Launcher gains armor on frames 1 to 6 |
| Defense | Perfect-dodge window +3 ticks. Block chip from techniques is 0. Wake-up invulnerability +15 ticks |
| Ki | Start each round with 1 segment. Perfect dodge gives +75 Ki. Charging is 30% faster |
| Movement | +1 air dash. Dash distance +25%. Air recovery is allowed from hit 1 |
| Ring-out | Knockback dealt +20%. Knockback taken −20% |
| Fighter-specific | Ren's Palm Burst charges twice as fast. Bo's Iron Body absorbs 2 hits. Mei's Flicker costs 0 once per round |

**Opponents:** each fight draws from the 4 fighters, with no fighter appearing twice in a row. Mirror matches are allowed. AI difficulty climbs: Easy, Normal, Normal, Hard, Hard. **Opponents get upgrades too,** 0, 1, 1, 2 and 3 random ones for fights 1 to 5, and the pre-fight screen shows them.

**Stages:** picked at random, but the Final is always the Tournament Ring.

**End of run:** a results screen shows the fights won, the upgrades taken and the run time. A local "best run" record is saved for each fighter.

**Meta progression:** none for beta. Unlocks, daily seeds and run-learned techniques come after beta.

**Determinism:** each run has a seed that drives the upgrade offers, opponents and stages, and the seed is shown on the results screen.

**How upgrades plug in (this is what makes pivoting out cheap):**
- The combat sim reads a `FighterModifiers` struct at match start, with things like damage multipliers, extra air dashes and window changes. It also exposes a small, fixed list of event hooks: on perfect dodge, on launcher hit, on round start, on ring-out knockback.
- The run logic lives in its own `run/` module that only builds a match config and reads the result. The combat code never knows a run exists.
- **To pivot out:** delete `run/` and add a plain 5-fight ladder that passes empty modifiers. That's about 2 to 3 days of work. The ~2 to 3 weeks spent on upgrade content and the Training screen would be the only real loss.

## 9. Art, audio, UI
- **Art:** stylized cel-shading with outlines and flat shadow ramps, using Godot's Compatibility renderer for the web. **[C]**
- Characters are low-to-mid-poly and anime-proportioned, with a limited palette per fighter to make silhouettes readable.
- **VFX:** speed lines, impact frames, afterimage ghosts, hit sparks. **Hit-stop:** 4 ticks on a light, 7 on a heavy, 12 on a super hit.
- **Audio:** punchy impact SFX are the top priority, plus voice grunts (store packs) and an upbeat tournament-style music loop per stage.
- **UI:** health bars at the top, Ki segments at the bottom corners, a round timer, and big readable combo and hit counters.

## 10. Technical rules (non-negotiable for future rollback)
- The combat sim runs at a **fixed 60 ticks per second**, separate from rendering.
- **No Godot physics in gameplay.** Hits use our own capsule and sphere overlap tests. Positions and velocities are stored as **integers in millimetres per tick**.
- Hitboxes and hurtboxes are **authored per move, per tick, in move data**. They are never read from animation bones.
- The whole game state is serializable (save, load, hash) every tick. Random numbers come from a seeded generator stored in that state.
- Visuals read the sim state and interpolate. They never write back into it.
