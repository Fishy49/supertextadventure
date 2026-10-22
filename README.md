# SuperTextAdventure

Welcome, ye adventurer!
SuperTextAdventure is three things:
1. An unglorified chat app.
2. A tool for telling stories with your friends.
3. The passion-project of a Ruby/Rails nerd.

The hope is that this application can provide a way to have a D&D-like experience in a nostalgic setting like the text-adventures of olde or even play a classic text-adventure!

This app currently supports a JSON format that allows single or multiplayer text adventures.
Additionally, this app supports a chat-like interface with a few handy tools (Dice rolling, health, inventory) so you can build your own adventure.

## Getting Started

### Prerequisites

- Ruby (version managed via `mise` - see `mise.toml`)
- Bundler
- PostgreSQL

### Setup

```sh
git clone <repo-url>
cd supertextadventure
bin/setup
```

This installs dependencies, prepares the database, and starts the dev server. If you just want to set up without starting the server, run `bin/setup --skip-server`.

To start the server later:

```sh
bin/dev
```

### First-Time Login

1. Visit `http://localhost:3000`
2. You'll be redirected to the **Setup** page where you create the **owner** account (username + password)
3. After setup you'll land on the **Invites** page - this is where you generate links to share with friends

### Inviting Players

The owner can create invite links from the **Invites** page (`/setup_tokens`):

1. Click **Generate** to create a new invite token
2. Copy the activation link and send it to a friend
3. They visit the link, pick a username and password, and they're in
4. Each invite link is single-use

## Game Modes

Both modes share one play screen: a transcript, a sidebar, and a prompt. They
have different front doors.

The engine speaks plain text, and the transcript gives that text roles: a room
name is set as a title, a character's line as speech, a refusal is dimmed, and
the exits and things in a room are words you can click to type the command for
them. The parser stays the only way into the engine; a click just types.
`TranscriptBlocks` is the one place that knows the engine's text conventions.

Above the transcript sits the status line: your room on the left, the turn
and your health on the right (a table shows its name and seats). It updates
after every command, the tab title follows the room, and the health number
flashes once when it changes. Coming back to a game marks what arrived while
you were away, and new text that lands while you are reading further up does
not drag you down; a "New text below" button offers the way.

1. **Worlds** - classic text adventures the engine runs. A world is a JSON
   file (or a World record built in the builder). The library lists every
   world; a world's page lists your games in it and anyone's games with an
   open seat. Starting a game is one card: solo, or with friends in a few
   seats you share by invite link. Games are "Game 1", "Game 2" per player
   per world unless you name them.
2. **Tavern** - live games with a human host, called tables. Opening a table
   is three short steps: name it, seats and who can sit down, house rules.
   The table page carries the invite link and the seats. An AI narrator is
   planned for this door.

## Current State of Development

This is an older app that is being rewritten and used as a testbed for agentic development utilizing a software-factory pattern.

Specs are written in markdown and placed in the `/specs` folder, then committed to main. A daily Claude job picks up these specs and processes them into a reviewable PR via the skills you'll see in the `.claude` folder.

This is very much a work-in-progress and certain app code might be orphaned/outdated while the application is restructured.

## Keyboard

The app is built to be driven from the keyboard. The first Tab press turns on
keyboard mode for the session: key caps appear beside anything with a hotkey,
and lists show their row numbers. Press `?` anywhere for the full list. The
short version: `Tab`, `j`, `k`, or the arrows move the selection bar, `1` to
`9` jump to a row, `Enter` opens it, `/` jumps to the prompt, `t` goes to the
tavern, and `n` starts a new game, world, or invite where there is one. Keys
never fire while a field has focus; `Esc` leaves the field.

The header shows where you are as a shell path. The footer carries the menu,
a legend of the keys that work on the current page, and a debug strip with the
request's real timings and record ids, the build sha, and a CPU meter that is
pure theater.

## QA Mode

Getting the app running and navigating to `/dev/game` will fire up a QA world that is small but representative of a lot of what can be done in the classic game engine. This world isn't really meant to be "fun" but allows you to quickly test things:
<img width="1645" height="959" alt="image" src="https://github.com/user-attachments/assets/edd9a96d-d224-4347-95d3-539d4de9073d" />

## World CLI

`bin/world` builds, inspects, validates, and play-tests worlds from a shell,
and is written so an agent can drive it: every command has `--json`, edits
write the file and then report what the validator found, and `play` runs a
world through the real engine with no database.

```sh
bin/world new games/my_world.json --name "My World"
bin/world add games/my_world.json rooms hall --name "The Hall" --in start
bin/world link games/my_world.json start north hall --both
bin/world check games/my_world.json
bin/world play games/my_world.json --script games/my_world.walkthrough.txt
```

Run `bin/world help` for every command and `bin/world explain` for the check
codes. Each shipped game in `games/` has a walkthrough script next to it that
the test suite plays through, so a game that cannot be finished fails CI.

## Website and Docs

The public site and the Classic Game Engine documentation live in `site/` and
deploy separately as a free static site. See `site/README.md`.
