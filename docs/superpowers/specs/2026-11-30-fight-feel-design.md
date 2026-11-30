# Fight feel design (piece A)

Status: confirmed in chat 2026-11-30, together with its plan. Base design stays in `docs/GDD.md`.

## Intent
Bring over the parts of Serpent X (`~/dev/games/serpent_x`, the prototype that inspired Kime) that are missed: a larger arena, charged ki attacks, and more styles of throws. Do it before the M2 fun gate so testers judge the fight with them in.

## Goals
- Tournament Ring grows from 13 m to about 18 m a side. Ring-outs stay.
- Palm Burst charges longer and hits harder, with clear charge effects.
- Four directional throws, same layout for every fighter.

## Non-goals
The technique pool (piece B), walled stages (M4), Meshy characters, training dummy modes, Vanish, delayed wakeup, the guard meter, new audio files, retuning strikes.

## Anti-goals
- Ring-outs so rare they stop mattering.
- Throw choices that can only be broken by guessing the direction. One E press breaks any throw.
- Copying Serpent X code. It uses `Area3D` hitboxes and floats; Kime stays integer and deterministic.

## Constraints
- `docs/HANDOFF.md` hard rules: fixed 60 ticks, no Godot physics in gameplay, integer millimetres, serializable state.
- `Moves.TABLE` is append-only: row order is the `move_id` stored in state.
- Original IP only.
- Web build keeps its performance target (`docs/BETA_SCOPE.md`).

## Approaches (order of work)
1. **A now, B in M4 (picked).** Testers judge the wanted throws and arena. The M2 gate slips about 2 to 3 weeks.
2. Playtest first, then both. Soonest feedback, but on the small ring and single throw.
3. Both before the gate. Gate slips 6 to 11 weeks and techniques may be wasted.

## Decisions

### Arena
- `Sim.RING_HALF` 6500 → 9000. Start positions unchanged.
- Scenery moves outward by the same amount so the camera never sits inside the stands.
- AI edge-awareness distances grow with the ring.
- Feel target: from 3 m inside the edge a forward heavy rings the rival out; from the centre it does not.

### Charged ki
- Any move can be chargeable (`charge` = maximum hold ticks, `charge_pct` = extra damage at full charge). The hold uses whichever key started the move, not always R.
- Palm Burst: hold up to 60 ticks (was 45), up to +80% damage (130 → 234), orb grows and flies faster.
- Effects, taken from Serpent X: aura while charging, pulses at the hands every 6 ticks, ground ring every 20 ticks, flash and sound at full charge. Existing sounds only.
- AI: Easy taps, Normal and Hard hold when zoning.

### Throws

| Input | Throw | Damage | Result |
|---|---|---|---|
| E | Shoulder toss (today's) | 120 | Over the shoulder, switches sides |
| W + E | Forward hurl | 100 | Long knockback, ring-out tool |
| S + E | Slam | 150 | Straight down, stays close |
| A + E / D + E | Side swing left / right | 110 | Tossed to that side |

- Direction is read when the throw starts, like heavy attacks. Reach, startup, whiff recovery and the 10-tick break window are unchanged.
- Side swings: A swings left, D swings right, and the player aims at the edge. There is no auto-aim.
- AI picks the throw that rings you out when one can.
- Bo's planned Giant Swing stays a technique.

### Animation
- Paired clips found in the Mixamo library: Shoulder Throw (already baked, currently unused) and Double Leg Takedown (not yet downloaded). No other usable pairs.
- Shoulder toss uses the shoulder pair, slam uses the takedown pair. Forward hurl and side swings use an existing attack clip for the thrower and a hit reaction for the victim.

## Left to the builder
Clip time windows (chosen by looking at them), victim view offset if a paired clip misaligns, effect colours and volumes, final AI distances.

## Needs a human
Whether the ring size and ring-out frequency feel right, and whether the throws read clearly.
