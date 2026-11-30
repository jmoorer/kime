# Fight Feel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A bigger ring, a stronger charged Palm Burst with visible charge effects, and four directional throws.

**Architecture:** All rules live in `sim/` as integer logic and move-table data. Throw variants are new `Moves.TABLE` rows stored in the existing `move_id` state field, so no new state is added. `view/` only reads state and events.

**Tech Stack:** Godot 4.7.2, typed GDScript, headless test runner `tests/test_runner.gd`.

**Spec:** `docs/superpowers/specs/2026-11-30-fight-feel-design.md`

## Global Constraints

- Integer millimetres and mm/tick in `sim/`. No floats, Nodes or Godot physics there.
- `Moves.TABLE` is append-only.
- `view/` never writes into sim state.
- No new audio files and no new dependencies.
- Original IP only: no franchise names.
- Work on a branch (`feat/fight-feel`), not `main`.

## Commands

```bash
godot --headless --path . --import                                              # fresh checkout
godot --headless --path . --script res://tests/test_runner.gd                   # exit 1 on failure
godot --headless --path . --fixed-fps 60 --script res://tests/flow_runner.gd    # menus and run flow
```

Baseline on 2026-11-30 (commit a653a0b): `Results: 117 passed, 0 failed`. A passing step means `0 failed` and no `SCRIPT ERROR` lines.

## Review Focus

- Direction released before a buffered throw starts: it is a neutral throw; direction still held: the directional one (Task 4).
- Fighter hit while charging: no orb, Ki stays spent, next charge starts from zero (Task 2).
- Directional throw broken with E: neither fighter takes damage (Task 4).
- Round ends mid-charge: next round starts uncharged (Task 2).
- Camera with a fighter at any ring edge: never inside the stands or scenery (Task 1, visual).

---

### Task 1: Larger ring

**Files:** Modify `sim/sim.gd` (`RING_HALF`), `view/stage.gd`, `input/ai_controller.gd:_think`. Test `tests/test_runner.gd`.

**Interfaces:** Produces `Sim.RING_HALF == 9000`.

- [ ] **Step 1: Record the performance baseline.** Run `godot --path . --script res://tools/perf.gd -- full` (needs a window). Note primitives and draw calls for Task 7.
- [ ] **Step 2: Write the failing test**

```gdscript
func test_ring_size_and_ring_out_reach() -> bool:
	assert_eq(Sim.RING_HALF, 9000, "18 m ring")
	var s := _fight()
	s.fighters[0].pos_x = Sim.RING_HALF - 4300
	s.fighters[1].pos_x = Sim.RING_HALF - 3000
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, 0, 0, 100)
	assert_eq(s.round_reason, 1, "forward heavy rings out from 3 m inside")
	s = _fight()
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, 0, 0, 100)
	assert_eq(s.phase, GameState.Phase.FIGHT, "no ring out from the centre")
	assert_eq(s.fighters[1].health < 1000, true, "centre heavy connected")
	return true
```

- [ ] **Step 3: Run tests.** Expected: FAIL `18 m ring`.
- [ ] **Step 4: Set `const RING_HALF := 9000`.** If the 3 m case fails, raise `heavy_f` `kb` in `sim/moves.gd`; if the centre case fails, lower it.
- [ ] **Step 5: Move scenery outward in `view/stage.gd`.** Compute `var out := (Sim.RING_HALF - 6500) * 0.001` and add it to: sand radius 12.5, temple distance 24, gate distance 19, banner pole and banner distance 17.2 (widen the 9-banner row to match), crowd seat and riser distance 11.0 (including riser box width and seat count per row), tree ring radius 27–48. Raise `directional_shadow_max_distance` from 24.0 to 30.0.
- [ ] **Step 6: AI distances.** In `_think`, change `edge < 2000` to `edge < 2600` and `edge_of(opp) < 1800` to `edge_of(opp) < 2500`.
- [ ] **Step 7: Run both test commands.** Expected: pass, including `hard beats easy`. If AI matches fail, adjust only the two AI distances.
- [ ] **Step 8: Look.** `godot --path .`, Versus: push each fighter to all four edges. Expected: camera never clips stands or scenery, shadows still present under both fighters. Also check a fighter at one edge with the rival at the far edge: if the camera enters the stands, clamp the separation term in `view/camera_rig.gd` (`sep` in `back` and `want`) instead of moving scenery further out.
- [ ] **Step 9: Commit** `feat: grow the tournament ring to 18 m`

---

### Task 2: Charge as move data

**Files:** Modify `sim/moves.gd`, `sim/sim.gd` (`_control_attack`, `_spawn_projectile`), `input/ai_controller.gd`. Test `tests/test_runner.gd`.

**Interfaces:**
- Produces: move fields `charge: int` (max hold ticks, 0 = not chargeable; replaces the bool) and `charge_pct: int`.
- Produces: `Sim.tech_button(char_id: int, move_name: String) -> int` returning `I.TECH_1`, `I.TECH_2` or `I.TECH_3` from the move's index in `Moves.TECHS[char_id]`.
- Produces: event `{"type": &"charge_full", "who": i}`, emitted once when `charge_held` reaches `charge`.
- Produces: `AIController._zone(me: FighterState) -> void`.

- [ ] **Step 1: Write the failing tests**

```gdscript
## Presses R, keeps holding for `hold` ticks, then lets the orb fly.
func _burst(hold: int) -> GameState:
	var s := _fight(4000)
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 1 + hold)
	return _go(s, 0, 0, 150)


func test_palm_burst_charge() -> bool:
	assert_eq(_burst(0).fighters[1].health, 870, "tapped damage")
	_events.clear()
	var s := _fight(4000)
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 120)
	s = _go(s, 0, 0, 150)
	assert_eq(s.fighters[1].health, 766, "full charge damage")
	assert_eq(_events.count(&"charge_full"), 1, "full charge announced once")
	var half := _burst(45).fighters[1].health
	assert_eq(half < 870 and half > 766, true, "partial charge in between (%d)" % half)
	return true


func test_charge_interrupted_and_reset() -> bool:
	var s := _fight()
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 30)
	s = _go(s, I.TECH_2, I.LIGHT)
	s = _go(s, I.TECH_2, 0, 60)
	assert_eq(_events.has(&"burst"), false, "hit cancels the orb")
	assert_eq(s.fighters[0].ki < 100, true, "ki stays spent")
	s.fighters[0].charge_held = 40
	s.fighters[1].health = 0
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 60)
	assert_eq(s.fighters[0].charge_held, 0, "new round starts uncharged")
	return true


func test_ai_charges_by_difficulty() -> bool:
	for d: int in [0, 1, 2]:
		var ai := AIController.new()
		ai.difficulty = d
		ai._zone(GameState.create(1).fighters[0])
		assert_eq(ai._plan.count(I.TECH_2), [1, 50, 90][d], "hold ticks at difficulty %d" % d)
	return true
```

- [ ] **Step 2: Run tests.** Expected: FAIL on full charge damage and missing `_zone`.
- [ ] **Step 3: Implement.** `DEFAULTS`: `"charge": 0, "charge_pct": 0`. `ren_burst`: `"charge": 60, "charge_pct": 80`. In `_control_attack`, hold while `m.charge > 0 and t == m.startup - 6 and input.held(tech_button(f.char_id, m.name)) and f.charge_held < m.charge`. In `_spawn_projectile`, bonus damage slot = `m.damage * m.charge_pct * f.charge_held / (100 * m.charge)` when `m.charge > 0`, else 0; speed stays `170 + f.charge_held`.
- [ ] **Step 4: Implement `_zone`.** Ren: Easy `_press(I.TECH_2, 40)`; Normal `_hold(I.TECH_2, 50)`; Hard `_hold(I.TECH_2, 90)`. Mei keeps `_press(I.TECH_2, 20)`. `&"zone"` calls it.
- [ ] **Step 5: Run tests.** Expected: pass, replay hash tests included.
- [ ] **Step 6: Commit** `feat: data-driven charged ki with longer, stronger Palm Burst`

---

### Task 3: Charge effects

**Files:** Modify `view/match.gd`. No sim changes.

**Interfaces:** Consumes `charge` field and `charge_full` event from Task 2.

- [ ] **Step 1: Implement.** A fighter is charging ki when `action == ATTACK`, `m.charge > 0`, `charge_held > 0` and `move_tick == m.startup - 6`. While true: aura emits. Track `var _charge_seen := [0, 0]` so each effect fires once per charge value. With `k = charge_held / m.charge`: every 6 ticks a `vfx.quad` flare at the hands (fighter position + facing × 0.7 m, height 1.25 m), glow colour, size `0.4 + 1.1k`, life 0.12; every 20 ticks a `vfx.shockwave` at the feet, size `1.2 + 1.4k`.
- [ ] **Step 2: Handle `&"charge_full"`.** White flare size 1.6 at the hands, `views[who].flash = 1.0`, `camera.add_shake(0.15)`, `sfx.play("perfect", quiet - 6.0)`.
- [ ] **Step 3: Run the flow test.** Expected: `Flow: passed`.
- [ ] **Step 4: Look.** Hold R as Ren: pulses grow, one clear full-charge flash, orb larger than a tap.
- [ ] **Step 5: Commit** `feat: charge-up effects for ki attacks`

---

### Task 4: Directional throws (sim)

**Files:** Modify `sim/moves.gd`, `sim/sim.gd` (`_try_actions`, `_start_move`, `_control_throw`). Test `tests/test_runner.gd`.

**Interfaces:**
- Produces: `Sim.throw_variant(buttons: int) -> String`, priority forward, back, left, right, else neutral.
- Produces: move rows `throw_neutral`, `throw_fwd`, `throw_slam`, `throw_left`, `throw_right`; new move field `toss: [forward, right]` in thousandths, thrower's frame.
- Produces: during `THROWING` and `THROWN`, the **thrower's** `move_id` identifies the variant.
- Removes: `THROW_HIT_TICK`, `THROW_END_TICK`, `THROW_DAMAGE` (grep for other users first).

Row values (`startup` = release tick, `active` = 0, `recovery` = 12):

| name | damage | kb | pop | toss |
|---|---|---|---|---|
| throw_neutral | 120 | 130 | 90 | [-1000, 0] |
| throw_fwd | 100 | 220 | 110 | [1000, 0] |
| throw_slam | 150 | 20 | -60 | [1000, 0] |
| throw_left | 110 | 160 | 90 | [0, -1000] |
| throw_right | 110 | 160 | 90 | [0, 1000] |

All have `startup: 48`.

- [ ] **Step 1: Write the failing tests**

```gdscript
func _throw(dir: int) -> GameState:
	var s := _go(_fight(), I.THROW | dir)
	return _go(s, 0, 0, 100)


func test_directional_throws() -> bool:
	var cases := {0: 880, I.FORWARD: 900, I.BACK: 850, I.LEFT: 890, I.RIGHT: 890}
	for dir: int in cases:
		assert_eq(_throw(dir).fighters[1].health, cases[dir], "damage for dir %d" % dir)
	var s := _throw(0)
	assert_eq(s.fighters[1].pos_x < s.fighters[0].pos_x, true, "neutral switches sides")
	s = _throw(I.FORWARD)
	assert_eq(s.fighters[1].pos_x - s.fighters[0].pos_x > 3500, true, "forward hurls far")
	s = _throw(I.BACK)
	assert_eq(Sim._dist(s.fighters[0], s.fighters[1]) < 1500, true, "slam stays close")
	assert_eq(_throw(I.RIGHT).fighters[1].pos_z > 1500, true, "right swing")
	assert_eq(_throw(I.LEFT).fighters[1].pos_z < -1500, true, "left swing")
	return true


func test_forward_throw_ring_out() -> bool:
	var s := _fight()
	s.fighters[0].pos_x = Sim.RING_HALF - 3000
	s.fighters[1].pos_x = Sim.RING_HALF - 1700
	s = _go(s, I.THROW | I.FORWARD)
	s = _go(s, 0, 0, 130)
	assert_eq(s.round_reason, 1, "rings out")
	assert_eq(s.fighters[0].rounds_won, 1, "thrower wins")
	return true


func test_directional_throw_can_be_broken() -> bool:
	for dir: int in [I.FORWARD, I.BACK, I.LEFT, I.RIGHT]:
		var s := _go(_fight(), I.THROW | dir)
		s = _go(s, 0, 0, 7)
		s = _go(s, 0, I.THROW)
		s = _go(s, 0, 0, 90)
		assert_eq([s.fighters[0].health, s.fighters[1].health], [1000, 1000], "broken, dir %d" % dir)
	return true


func test_buffered_throw_reads_held_direction() -> bool:
	for held: int in [I.FORWARD, 0]:
		var s := _go(_fight(4000), I.LIGHT) # whiffed jab, 19 ticks
		s = _go(s, 0, 0, 13)
		s = _go(s, I.FORWARD | I.THROW)
		s = _go(s, held, 0, 7)
		var want := "throw_fwd" if held != 0 else "throw_neutral"
		assert_eq(s.fighters[0].action, A.THROWING, "buffered throw started")
		assert_eq(Moves.get_move(s.fighters[0].move_id).name, want, "held %d" % held)
	return true
```

- [ ] **Step 2: Run tests.** Expected: FAIL.
- [ ] **Step 3: Implement.** `_try_actions` calls `_start_move(s, i, throw_variant(input.buttons))`. `_start_move` branches on `move_name.begins_with("throw_")` and stores `f.move_id`. In `_control_throw`, release at `m.startup`, end at `Moves.total(m)`, take `damage`, `kb`, `pop` from the row; velocity: `vel_x = (face_x * toss[0] - face_z * toss[1]) * kb / 1000000`, `vel_z = (face_z * toss[0] + face_x * toss[1]) * kb / 1000000`. Keep damage and knockback modifiers as today.
- [ ] **Step 4: Run tests.** Expected: pass, including the existing `throw damage through block` (880). Tune only `kb`/`pop` if a distance assertion misses.
- [ ] **Step 5: Commit** `feat: directional throws`

---

### Task 5: AI throw choice

**Files:** Modify `input/ai_controller.gd`. Test `tests/test_runner.gd`.

**Interfaces:**
- Consumes `Sim.throw_variant` mapping from Task 4.
- Produces: `AIController._throw_mask(me: FighterState, opp: FighterState) -> int`, a direction mask (0 = neutral), without the `THROW` bit.

- [ ] **Step 1: Write the failing test**

```gdscript
func test_ai_throws_toward_the_edge() -> bool:
	var ai := AIController.new()
	var s := _fight()
	var me := s.fighters[0]
	var opp := s.fighters[1]
	me.pos_x = Sim.RING_HALF - 3000
	opp.pos_x = Sim.RING_HALF - 1700
	assert_eq(ai._throw_mask(me, opp), I.FORWARD, "hurl out")
	me.pos_x = Sim.RING_HALF - 800
	opp.pos_x = Sim.RING_HALF - 2100
	me.face_x = -1000
	assert_eq(ai._throw_mask(me, opp), 0, "toss over the shoulder and out")
	s = _fight()
	assert_eq(ai._throw_mask(s.fighters[0], s.fighters[1]) in [0, I.BACK], true, "centre")
	return true
```

- [ ] **Step 2: Run tests.** Expected: FAIL, missing function.
- [ ] **Step 3: Implement.** Estimated travel: forward 5500, neutral 3000, sides 3800 mm, from the point 800 mm in front of `me`, along the toss direction. Return the direction whose landing point is farthest outside the ring. If none lands outside, return `I.BACK` on `_roll(50)`, else 0.
- [ ] **Step 4: Use it.** Replace the `&"throw"` action with: press `mask | I.THROW`, hold `mask` 3 ticks, wait 17.
- [ ] **Step 5: Run tests.** Expected: pass, including `hard beats easy`.
- [ ] **Step 6: Commit** `feat: AI aims throws at the ring edge`

---

### Task 6: Throw animation

**Files:** Modify `tools/bake_assets.gd`, `view/anim_map.gd`, `tools/pose_sheet.gd`; regenerate `assets/baked/anims.res`. Test `tests/test_runner.gd`.

**Interfaces:**
- Consumes the thrower's `move_id` (Task 4).
- Produces: `AnimMap.THROWS: Dictionary` — move name → `{"attacker": [clip, start, contact, end], "victim": [clip, start, end]}`.

| Variant | Attacker clip | Victim clip |
|---|---|---|
| throw_neutral | `throw` | `thrown` |
| throw_slam | `takedown` | `taken_down` |
| throw_fwd | `mma_kick` | `hit_body` |
| throw_left | `spin_kick` | `hit_body` |
| throw_right | `roundhouse` | `hit_body` |

- [ ] **Step 1: Write the failing test**

```gdscript
func test_every_throw_has_animation() -> bool:
	var lib: AnimationLibrary = load("res://assets/baked/anims.res")
	for n: String in ["throw_neutral", "throw_fwd", "throw_slam", "throw_left", "throw_right"]:
		assert_eq(AnimMap.THROWS.has(n), true, n)
		for who: String in ["attacker", "victim"]:
			assert_eq(lib.has_animation(AnimMap.THROWS.get(n, {}).get(who, ["?"])[0]), true, n + " " + who)
	return true
```

- [ ] **Step 2: Get the clips.** With the `mcp__assets__get_animation` tool, download "Double Leg Takedown - Attacker" (`c9cd05cf-b96c-11e4-a802-0aaa78deedf9`) and "- Victim" (`c9cd0691-b96c-11e4-a802-0aaa78deedf9`) into `~/game_assets/mixamo-library/animations/`. Needs a valid Mixamo token. If unavailable, point `throw_slam` at `knee_combo` / `hit_body`, and tell the user.
- [ ] **Step 3: Bake.** Add `"takedown": "c9cd05cf", "taken_down": "c9cd0691"` to `CLIPS`; run `godot --headless --path . --script res://tools/bake_assets.gd`. Expected: `0 missing`.
- [ ] **Step 4: Extend `tools/pose_sheet.gd`** to render each throw with **both** fighters posed from sim state (thrower `THROWING`, `stun = 1`; victim `THROWN`, 800 mm in front) at action ticks 8, 28 and 46.
- [ ] **Step 5: Implement `THROWS`** and use it in `AnimMap.pose` for `THROWING` (with `stun == 1`) and `THROWN`; the victim looks up `s.fighters[1 - i].move_id`. Map action ticks 0–48 onto the clip window. Keep the current reach and recovery poses. Clips are several seconds long and hips are locked in x and z, so pick windows from the sheet. If a pair visibly misaligns, offset the victim in `view/`, never in `sim/`.
- [ ] **Step 6: Run tests and the pose sheet** (`godot --path . --script res://tools/pose_sheet.gd -- /tmp/poses.png 0 1.0`, then fighter 1). Expected: tests pass; both bodies connect at each tick, no body fully inside the other.
- [ ] **Step 7: Commit** `feat: throw animations per direction`

---

### Task 7: Text, docs, performance

**Files:** Modify `view/main.gd` (`HOW_TO`), `README.md`, `docs/GDD.md`, `docs/ROADMAP.md`.

- [ ] **Step 1:** `HOW_TO` throw line: `THROW  E beats block · W, S, A or D with E: hurl, slam, swing left or right · press E when grabbed to break free`.- [ ] **Step 2:** README controls: throw row lists the directions (hotseat: arrows + P). GDD: replace the throw row in §5.2 with the spec table, add the charge numbers to §5.6, note the 18 m ring in §5.7. ROADMAP: mark the fight-feel step done.
- [ ] **Step 3:** Run both test commands. Expected: pass.
- [ ] **Step 4:** `godot --path . --script res://tools/perf.gd -- full` and compare with the Task 1 baseline; export web (README commands) and confirm 60 fps in a browser. If draw calls or frame rate got clearly worse, reduce added crowd seats first.
- [ ] **Step 5:** Commit `docs: directional throws, charge and ring size`
- [ ] **Step 6:** Report the human checks from the spec: ring size, ring-out frequency, throw readability. Then the M2 playtest gate runs.
