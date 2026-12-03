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
   Style-specific animation is out of scope.
3. **Attrition.** Damage partly carries between fights, and one prep action is picked between fights:
   recover, train (an extra scroll) or scout (see the personality early). GDD 8.1 chose no carry-over
   so run fights match Versus. This part tests whether that choice holds.

## Not in scope
Bo, Odo and the Quaternius skins on other branches. Body scaling (sim hurtboxes do not scale, so a
bigger-looking fighter would mislead). Named rivals with history, meta progression, multiplayer.
