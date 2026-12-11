# M2 playtest gate

Build: branch `exp/kime-focus-roguelike` (3-pip Focus, Kime Prime, Counter-hit, Just Guard, Guard Shatter).
Gate (ROADMAP M2): 5 playtesters play 10 rounds each vs AI; **pass = at least 3 of 5 want to keep playing.** If it fails, iterate before any art work.

## Launch (muted, stays in the background)
```sh
open -g -n -a /Applications/Godot.app --args --path ~/Developer/game-studio/games/kime --audio-driver Dummy
```
Drop `--audio-driver Dummy` for a tester who should hear the game.

## Controls (from README)
| Input | Action |
|---|---|
| WASD, double-tap | Move around your rival, dash |
| Left / right click, or V / B | Light string / heavy (+W ring-out blow, +S launcher, +A or D sweep) |
| Space | Jump, double jump, air dash with a direction, recover when knocked away |
| Shift, + direction | Block, dodge |
| E, + direction | Throw (+W hurl, +S slam, +A or D swing), or break a throw |
| Q R F, Q+R | Techniques, super (3 Focus pips) |
| C | Kime Prime: spend 1 Focus pip so the next heavy, throw or technique is a Kime Strike |
| Esc | Pause |

## What to play
Title screen → **Versus** → pick Ren or Mei → leave **Difficulty: Normal** (the default) → **FIGHT**.
A match is best of 3 (first to 2 rounds). Keep starting new matches until you have played **10 rounds**. Switch fighters if you like. No coaching beyond the controls table.

## Scores
Fill one row per tester after their 10th round.

| Tester | Rounds played | Rounds won | Wants to keep playing? (Y/N) | Notes |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |

**Result:** ___ of 5 want to keep playing → PASS (≥ 3) / ITERATE (< 3)

## Questions (ask after the 10 rounds)
1. **Focus meter:** did you notice the 3 pips filling, and did you know what made them fill?
2. **Counter-hit / Just Guard:** did you ever land a Counter-hit or a Just Guard on purpose? How did it feel when you did?
3. **Kime Strike:** did you use C (Kime Prime) before a heavy, throw or technique? Was the payoff worth the pip?
4. **Spend or save:** with full Focus, did you prefer the super or Kime Strikes, and why?
