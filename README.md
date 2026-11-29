# Kime

An original 3D third-person 1v1 martial-arts fighter. Godot 4.7, GDScript, web export.

Start with [docs/HANDOFF.md](docs/HANDOFF.md), then [GDD](docs/GDD.md), [BETA_SCOPE](docs/BETA_SCOPE.md) and [ROADMAP](docs/ROADMAP.md).

## Layout
| Folder | Purpose |
|---|---|
| `sim/` | Pure deterministic logic: `GameState`, `FighterState`, `Sim.step`, collision, move data. Integers (mm) only, no Nodes or physics. |
| `input/` | Keyboard/mouse → `InputFrame` and `AIController` (emits `InputFrame` too). The 8-tick input buffer lives in the sim. |
| `view/` | Scenes that read sim state and interpolate. Never write back. |
| `run/` | Tournament Run only. Nothing else may import it. |
| `data/` | Empty for now: moves are in `sim/moves.gd`, upgrades in `run/upgrades.gd`. |
| `tools/` | Replay recorder, hitbox overlay, etc. |
| `tests/` | Headless test runner, including the 10,000-tick replay hash test. |

## Play
Tournament Run (5 fights, pick a scroll after each win) or Versus against the AI. Ren (X Bot) and Mei (Y Bot).

| Input | Action |
|---|---|
| WASD, double-tap | Move around your rival, dash |
| Left / right click | Light string / heavy (+W ring-out blow, +S launcher, +A or D sweep) |
| Space | Jump, double jump, air dash with a direction, recover when knocked away |
| Shift, + direction | Block, dodge |
| E | Throw, or break a throw |
| Q R F, Q+R | Techniques, super |
| C (hold) | Charge Ki |
| Esc | Pause |

## Assets
`assets/baked/` holds X Bot, Y Bot and the Mixamo clips as Godot resources, made by `tools/bake_assets.gd` from a local library. Mixamo terms apply: do not publish them as a standalone asset collection. Sounds come from `tools/gen_sfx.py`.

## Commands
```bash
godot --headless --path . --import                              # after a fresh checkout
godot --headless --path . --script res://tests/test_runner.gd   # tests; exit code 1 on failure
godot --headless --path . --fixed-fps 60 --script res://tests/flow_runner.gd   # menu and run flow
godot --headless --path . --script res://tools/bake_assets.gd   # rebuild models and clips
python3 tools/gen_sfx.py                                        # rebuild sounds
godot --path . --script res://tools/pose_sheet.gd -- poses.png 0 1.0   # attack poses at contact
mkdir -p build/web && godot --headless --path . --export-release "Web" build/web/index.html
python3 -m http.server -d build/web 8000                        # play at localhost:8000
```

CI (`.github/workflows/ci.yml`) runs the tests and publishes the web build to GitHub Pages on every push to `main`. Set **Settings → Pages → Source** to "GitHub Actions".
