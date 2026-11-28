# run/ — Tournament Run

Bracket, seed, upgrade offers and building a match config. **Nothing in `sim/`, `input/` or `view/` may import from here.** The run talks to combat only by passing `FighterModifiers` in at match start and reading the result.

To drop the mode (GDD §8.1), delete this folder and add a plain 5-fight ladder.
