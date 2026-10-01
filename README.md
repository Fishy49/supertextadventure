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

All modes use the same interface which is a free-text field that allows the player to interact with the game.

1. **Classic Text Adventure** - a JSON powered text adventure that defines an entire world. Rather than pitting your skills against an AI or a human, this is a deterministic text-adventure and the format of the JSON file supports complex and rich gameplay
2. **Chat Mode** - A simple chat interface where a "host" is designated and "runs" the game while players talk their way through the game. The idea is that the host will run things similar to a D&D game but role-play as a text-parser.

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
