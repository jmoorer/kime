# Kime

An original 3D third-person 1v1 martial-arts fighter. Godot 4.7, GDScript, web export.

Start with [docs/HANDOFF.md](docs/HANDOFF.md), then [GDD](docs/GDD.md), [BETA_SCOPE](docs/BETA_SCOPE.md) and [ROADMAP](docs/ROADMAP.md).

## Layout
| Folder | Purpose |
|---|---|
| `sim/` | Pure deterministic logic: `GameState`, `FighterState`, `Sim.step`, collision, move data. Integers (mm) only, no Nodes or physics. |
| `input/` | Keyboard/mouse → `InputFrame`, input buffer, `AIController` (emits `InputFrame` too). |
| `view/` | Scenes that read sim state and interpolate. Never write back. |
| `run/` | Tournament Run only. Nothing else may import it. |
| `data/` | Moves, fighters, upgrades. |
| `tools/` | Replay recorder, hitbox overlay, etc. |
| `tests/` | Headless test runner, including the 10,000-tick replay hash test. |

## Commands
```bash
godot --headless --path . --import                              # after a fresh checkout
godot --headless --path . --script res://tests/test_runner.gd   # tests; exit code 1 on failure
mkdir -p build/web && godot --headless --path . --export-release "Web" build/web/index.html
python3 -m http.server -d build/web 8000                        # play at localhost:8000
```

CI (`.github/workflows/ci.yml`) runs the tests and publishes the web build to GitHub Pages on every push to `main`. Set **Settings → Pages → Source** to "GitHub Actions".
