# Classic Game Engine

Everything that plays, checks and edits a world. How to write a world is in the
docs (`site/views/docs/`), and `bin/world` is the command line.

The engine reads and writes no database, clock or global randomness. The same
state and the same command always give the same result.

## Parts

- **World**: a JSON document with rooms, items, npcs and creatures. `contract/` says what is valid.
- **State**: one game as plain data, with a copy of its world and the seed of its dice.
- **Engine**: `Engine.execute(state:, player_id:, command_text:)` gives the events and the new state.
- **CommandParser**: turns typed text into a verb, a target and a modifier.
- **Turn**: decides what a command may do now and what it sets in motion.
- **Handlers**: what each kind of command does, as a list of events.
- **Event**: one thing that happened, as plain data, with who may see it.
- **Narrator**: the only place that puts events into words, for one reader.
- **View**: what one player can see and do now. Everything that shows a game reads this.
- **Search**: plays a game in every way that matters, to prove that its goal can be reached.
- **Proposal**: a game master's change, made if it fits the world and refused if not.
- **Api**: all of this in four calls, with JSON in and out: `view`, `act`, `propose`, `check`.
- **WorldValidator, WorldLinter, WorldEditor, CLI**: errors, advice, edits and `bin/world`.

## In the app

`ClassicCommandJob` locks the game row. `ClassicPlay` calls `Api` with
`game.state`, saves the new state once in `games.game_state`, and gives each
player their own story. Chat games use none of this.
