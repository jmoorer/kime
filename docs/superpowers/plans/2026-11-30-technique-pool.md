# Technique Pool Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ten new techniques learned during a Tournament Run, with a free starting ki attack for fighters that have none.

**Architecture:** A fighter's technique list becomes match config in `FighterModifiers.techs`; `run/` builds it and the sim only reads it. Techniques stay rows in `Moves.TABLE` with behaviour flags. Projectiles remember which move spawned them.

**Tech Stack:** Godot 4.7.2, typed GDScript, headless test runner.

**Spec:** `docs/superpowers/specs/2026-11-30-technique-pool-design.md`

## Before starting

- The M2 fun gate has passed and piece A (`2026-11-30-fight-feel.md`) is merged.
- This plan was written against commit a653a0b **before** piece A. Re-read `sim/sim.gd`, `sim/moves.gd`, `input/ai_controller.gd` and `view/` first, and correct names or numbers that changed (Bo or Odo may exist by then: they need `AnimMap` entries too).
- Branch: `feat/technique-pool`.

## Global Constraints

- Integer sim; no Nodes or Godot physics in `sim/`.
- `Moves.TABLE` is append-only. Every new state value is listed in `FIELDS` or the projectile stride.
- Loadouts reach combat only through `FighterModifiers`. `sim/` never imports `run/`.
- Versus kits and supers do not change.
- Original names only.

## Review Focus

- Replacing the only ki attack with a non-ki technique: that slot is not offered (Task 6).
- Save and load with several live projectiles of different kinds: same hash as uninterrupted (Task 2).
- Mirror Parry against a throw, projectile or super: no parry (Task 5).
- Q + R super still works after Q or R is replaced (Task 1).
- Mine still on the field when a round ends: gone next round (Task 5).

## Commands

Same as piece A: `tests/test_runner.gd` and `tests/flow_runner.gd`, headless.

---

### Task 1: Loadout in match config

**Files:** `sim/fighter_modifiers.gd`, `sim/sim.gd`, `view/match.gd`, tests.

**Interfaces:**
- Produces: `FighterModifiers.techs: Array = []` (empty = default kit; else exactly 4 move names, Q R F super).
- Produces: `Sim.tech_names(s: GameState, i: int) -> Array`. Every reader of `Moves.TECHS[char_id]` uses it, including piece A's `tech_button`, which becomes `tech_button(s, i, move_name)`.

- [ ] **Step 1: Failing test** `test_loadout_from_modifiers`: with `mods[0].techs = ["ren_fang", "ren_burst", "ren_step", "ren_super"]`, pressing `TECH_1` starts `ren_fang`; `TECH_1 | TECH_2` with 300 Ki starts `ren_super`; empty `techs` keeps `ren_step` on Q.
- [ ] **Step 2:** Run, expect FAIL. **Step 3:** Implement. **Step 4:** Run, expect pass.
- [ ] **Step 5: Commit** `refactor: technique loadout comes from match config`

### Task 2: Projectiles carry their move

**Files:** `sim/game_state.gd`, `sim/sim.gd`, `view/match.gd`, `view/hitbox_view.gd`, `input/ai_controller.gd`, tests.

**Interfaces:**
- Produces: `PROJECTILE_STRIDE := 10` (index 9 = move id), `MAX_PROJECTILES := 8`.
- Produces: move fields `proj_speed: int = 170` (mm/tick), `proj_life: int = 0` (0 = today's distance-based life), `spread: Array = [0]` (one orb per entry, sideways mm/tick), `ki_attack: bool = false` (true on `ren_burst`).
- `projectile_radius` and the hit use the stored move instead of `ren_burst`.

- [ ] **Step 1: Failing test** `test_projectile_keeps_its_move`: a hand-written projectile whose move id is `ren_fang` deals 100 on contact and one with `ren_burst` deals 130; save/load mid-flight with two live projectiles gives the same hash after 200 ticks.
- [ ] **Step 2–4:** fail, implement, pass. All existing tests stay green.
- [ ] **Step 5: Commit** `refactor: projectiles remember their move`

### Task 3: Names and animation per move

**Files:** `sim/moves.gd`, `view/anim_map.gd`, `view/match.gd`, tests.

**Interfaces:**
- Produces: `Moves.POOL: Array[String]`, empty in this task.
- Produces: move fields `title: String` and `role: String` — one of `zone`, `approach`, `anti_air`, `evade`, `dive`, `counter`, `trap`, `strike`.
- Roles: `ren_step` evade, `ren_burst` zone, `ren_fang` anti_air, `mei_flicker` evade, `mei_rush` approach, `mei_dive` dive.
- `TECH_NAMES` is deleted; HUD reads `title` (supers keep their upper-case titles).

- [ ] **Step 1: Failing test** `test_every_tech_has_title_role_and_animation`: for each move named in `Moves.TECHS` and `Moves.POOL`, `title` is non-empty, and `AnimMap.MOVES[name]` exists with a non-null entry for **both** fighters if the move is in the pool.
- [ ] **Step 2–4:** fail, implement, pass; flow test passes.
- [ ] **Step 5: Commit** `refactor: technique names and roles live in move data`

### Task 4: Five techniques from existing flags

**Files:** `sim/moves.gd`, `view/anim_map.gd`, tests.

**Interfaces:** Adds these five names to `Moves.POOL`; produces `Moves.KI_STARTERS := ["needle_shot", "spirit_fan"]`.

| name / title | cost | startup, active, recovery | data |
|---|---|---|---|
| `needle_shot` Needle Shot | 100 | 12, 1, 18 | damage 60, hitstun 22, blockstun 10, projectile, ki_attack, proj_speed 280, r 220, role zone |
| `spirit_fan` Spirit Fan | 200 | 20, 1, 26 | damage 55, hitstun 28, projectile, ki_attack, spread [-45, 0, 45], charge 60, charge_pct 60, r 300, role zone |
| `phantom_strike` Phantom Strike | 100 | 10, 4, 22 | damage 70, teleport "behind", invuln 10, reach 1100, role approach |
| `gale_rush` Gale Rush (+ `gale_end`) | 200 | 12, 24, 22 | damage 40, hits 4, hit_every 6, lunge 190, finisher: damage 60, kb 150, knockdown 120, role approach |
| `sky_hammer` Sky Hammer | 100 | 12, 40, 14 | air, dive, damage 90, knockdown 90, kb 100, reach 800, y 500, r 600, role dive |

All have `tech: true`; anything not listed copies the matching `ren_*` / `mei_*` technique. Clips (both bodies, already baked): shots `cast` or `fireball`, strike `hook_body`, rush `combo` / `butterfly`, dive `flying_kick`.

- [ ] **Step 1: Failing test** `test_pool_techniques`: parameterised like `test_every_tech_and_super`: each pool move placed on Q via `mods[0].techs` spends its cost, damages a rival at a suitable gap (airborne attacker for `sky_hammer`), and returns to `IDLE`; a fully charged `spirit_fan` does more total damage than a tapped one.
- [ ] **Step 2–4:** fail, add rows and animation entries, pass.
- [ ] **Step 5:** Pose sheet both fighters; fix clip windows until contact reads.
- [ ] **Step 6: Commit** `feat: first five pool techniques`

### Task 5: Five techniques with new behaviour

Split into one commit per technique; each is test, fail, implement, pass.

**Files:** `sim/moves.gd`, `sim/sim.gd`, `view/anim_map.gd`, `view/match.gd`, tests.

| name | cost, frames | new field and rule | test asserts |
|---|---|---|---|
| `mirror_parry` | 100; 3, 0, 25 | `parry: 18` — a strike landing on move ticks 3–20 deals nothing; parrier teleports behind the attacker, goes `IDLE`, 8 ticks invulnerable. Not for throws, projectiles, supers | strike parried and parrier behind; projectile, throw and super all still land |
| `shadow_bind` | 100; 14, 1, 20 | `bind: 70` — projectile, damage 10, kb 0; unblocked hit on a rival with `combo_hits == 0` sets `stun = 70`, otherwise normal hitstun 18 | stun 70 from neutral; 18 mid-combo; block gives blockstun only |
| `hunting_wisp` | 200; 22, 1, 26 | `homing: 4` mm/tick of sideways steering per tick; speed 90, life 150, damage 110, ki_attack | hits a rival who strafed after release; dodge still evades |
| `lantern_mine` | 100; 16, 1, 20 | `mine: 30` arm ticks; stationary, spawned 1500 mm ahead and clamped inside the ring, life 600, damage 100, launch 150; recasting replaces the owner's mine | harmless before arming, launches after, only one per owner, gone next round |
| `thiefs_palm` | 100; 14, 4, 24 | `drain: 60` — unblocked hit moves up to 60 Ki from rival to attacker; damage 50 | Ki totals; never below 0 or above 300; nothing on block |

Roles: parry counter, bind and wisp zone, mine trap, palm strike. Clips: `block`, `cast`, `fireball`, `cast`, `jab`.

- [ ] Parry, bind, wisp, mine, palm (five red-green-commit cycles, tests named `test_<name>`).
- [ ] **Last:** replay hash test passes; all ten names are in `Moves.POOL`; run `test_pool_techniques` over all ten, skipping the damage assertion for `mirror_parry` and `lantern_mine`.

### Task 6: Run rules

**Files:** `run/tournament.gd`, tests.

**Interfaces:**
- Produces on `Tournament`: `kit: Array` (4 names, player), `opponent_kit: Array`,
  `needs_ki_pick() -> bool` (no `ki_attack` move in Q R F),
  `allowed_slots(move: String) -> Array[int]` (0–2, excluding the sole ki-attack slot when `move` is not a ki attack),
  `learn(move: String, slot: int) -> bool` (false if slot not allowed),
  `technique_offer() -> String` ("" half the time; never a move already in `kit`).
- `match_config()` sets `mods[0].techs = kit`, `mods[1].techs = opponent_kit`.

- [ ] **Step 1: Failing tests**

```gdscript
func test_run_techniques() -> bool:
	assert_eq(Tournament.new(0, 5).needs_ki_pick(), false, "Ren has Palm Burst")
	var run := Tournament.new(1, 5)
	assert_eq(run.needs_ki_pick(), true, "Mei picks")
	assert_eq(run.learn("needle_shot", 0), true, "learns on Q")
	assert_eq(run.needs_ki_pick(), false, "satisfied")
	assert_eq(run.allowed_slots("gale_rush"), [1, 2], "sole ki slot is protected")
	assert_eq(run.allowed_slots("spirit_fan"), [0, 1, 2], "ki can replace ki")
	assert_eq(run.learn("gale_rush", 0), false, "refused")
	assert_eq(run.match_config().mods[0].techs[0], "needle_shot", "reaches combat")
	for seed in 50:
		var r := Tournament.new(seed % 2, seed + 1)
		for fight in 5:
			assert_eq(r.opponent_kit.slice(0, 3).any(func(n: String) -> bool:
				return Moves.get_move(Moves.id_of(n)).ki_attack), true, "rival ki, seed %d fight %d" % [seed, fight])
			var offer := r.technique_offer()
			assert_eq(offer == "" or not offer in r.kit, true, "no duplicate offer")
			r.finish_fight(true)
	return true
```

Add a second assertion block: the same seed gives the same offers and rival kits.

- [ ] **Step 2–4:** fail, implement in `_roll_opponent` and new methods (starter for rivals lacking ki; one learned technique in fights index 2, 3, 4 on an allowed slot), pass.
- [ ] **Step 5: Commit** `feat: tournament techniques and starting ki attack`

### Task 7: Run screens

**Files:** `view/main.gd`, `tests/flow_runner.gd`.

- [ ] **Step 1:** Update the flow test: choosing Mei and entering the tournament shows a page titled `PICK A KI ATTACK` with two technique buttons and then Q/R/F buttons; Ren goes straight to the pre-fight page. On upgrade screens, the technique card, when present, is the **third** card; picking it shows only `allowed_slots`, and a `Back` button returns to the same offers.
- [ ] **Step 2:** Run, expect FAIL.
- [ ] **Step 3:** Implement. Roll offers once per screen and keep them, so `Back` cannot reroll. Pre-fight page lists both kits' Q R F titles. A technique pick consumes one of `picks_left`.
- [ ] **Step 4:** Flow test passes (update its "5 scrolls" check to count scrolls plus techniques).
- [ ] **Step 5: Commit** `feat: learn techniques between fights`

### Task 8: AI by role

**Files:** `input/ai_controller.gd`, tests.

**Interfaces:** Produces `AIController._tech_mask(s: GameState, me: FighterState, role: String) -> int` — button of the first affordable Q/R/F with that role that is usable now (air check), else 0.

- [ ] **Step 1: Failing test** `test_ai_uses_roles`: with a kit holding `gale_rush` on Q, `_tech_mask(..., "approach") == I.TECH_1`; 0 without enough Ki; and over the 8 AI matches with random pool kits, every match finishes.
- [ ] **Step 2–4:** fail; replace every `char_id`-based technique press (follow-up, anti-air, zone, mid-range) with role lookups, falling back to the current non-technique action on 0; use `charge` data for hold length; add `counter` (when defending) and `trap` (when far); pass, including `hard beats easy`.
- [ ] **Step 5: Commit** `feat: AI picks techniques by role`

### Task 9: Balance check and docs

**Files:** `view/main.gd` (`HOW_TO`), `docs/GDD.md` (§5.6, §6, §8.1), `docs/BETA_SCOPE.md`, `docs/ROADMAP.md`, `README.md`.

- [ ] **Step 1:** Test `test_no_free_loop`: for every pool move, `cost >= 100` and `drain < cost`.
- [ ] **Step 2:** Update docs: pool and run rules; move "learning techniques during a run" from Post-beta to Beta; note the 3-technique cap still holds.
- [ ] **Step 3:** Both test commands pass; play one full run as Mei in the web build.
- [ ] **Step 4:** Commit `docs: technique pool`. Report the human checks from the spec.
