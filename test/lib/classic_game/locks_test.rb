# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # Everything that opens a locked exit, played through the engine.
  class LocksTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    LOCKED = { "to" => "vault", "keywords" => ["gate"], "locked_msg" => "Locked." }.freeze

    test "an exit that needs an item opens for one passage, then locks again" do
      game = game_with_exit(LOCKED.merge("use_item" => "key"), inventory: ["key"])

      assert_equal "Locked.", play(game, "north")
      assert_includes play(game, "use key on gate", "north"), "Vault"
      assert_equal "Locked.", play(game, "south", "north")
      assert_includes play(game, "use key on gate", "north"), "Vault"
    end

    test "an exit that is already open does not eat a second key" do
      game = game_with_exit(LOCKED.merge("use_item" => "key", "consume_item" => true), inventory: %w[key])

      play game, "use key on gate"
      put_player(game, player_state_in("hall", inventory: ["key"]))

      assert_equal "That won't do anything.", play(game, "use key on gate")
      assert_equal ["key"], game.player_state(1)["inventory"]
    end

    test "an exit with permanently_unlock stays open" do
      game = game_with_exit(LOCKED.merge("use_item" => "key", "permanently_unlock" => true), inventory: ["key"])

      assert_includes play(game, "use key on gate", "north", "south", "north"), "Vault"
    end

    test "a dice roll opens any locked exit for good" do
      [{ "requires_flag" => "never" }, { "requires" => "crown" }, { "use_item" => "crown" }].each do |lock|
        game = game_with_exit(LOCKED.merge(lock), inventory: ["pick"])

        assert_includes play(game, "use pick", "roll", "north"), "Vault", lock
        assert_includes play(game, "south", "north"), "Vault", lock
      end
    end

    test "an unlock item that needs a target only works on what it unlocks" do
      unlock = { "type" => "unlock", "requires_target" => true, "sets_flag" => "open", "success_msg" => "Click." }
      rod = { "type" => "unlock", "requires_target" => true, "sets_flag" => "charged", "success_msg" => "Zap." }
      hall = { "name" => "Hall", "description" => "Dusty.", "items" => %w[chest rug],
               "exits" => { "north" => LOCKED.merge("requires_flag" => "open"), "south" => "yard" } }
      world = build_world(
        rooms: { "hall" => hall, "yard" => { "name" => "Yard", "description" => "Open.", "exits" => { "north" => "hall" } },
                 "vault" => { "name" => "Vault", "description" => "Shiny.", "exits" => {} } },
        items: { "key" => { "name" => "Key", "on_use" => unlock }, "rod" => { "name" => "Rod", "on_use" => rod },
                 "rug" => { "name" => "Rug" },
                 "chest" => { "name" => "Chest", "is_container" => true, "locked" => true, "unlock_flag" => "open" } }
      )
      start = -> { build_game(world_data: world, player_state: player_state_in("hall", inventory: %w[key rod])) }

      game = start.call
      assert_equal "Use the Key on what?", play(game, "use key")
      assert_equal "You can't use that there.", play(game, "use key on banana")
      assert_equal "You can't use that there.", play(game, "use key on rug")
      assert_equal "You can't use that there.", play(game, "south", "use key on gate")
      assert_nil game.get_flag("open")

      assert_equal "Click.", play(game, "north", "use key on gate")
      assert_includes play(game, "north"), "Vault"
      assert_equal "Click.", play(start.call, "use key on north")
      assert_equal "Click.", play(start.call, "use key on chest")

      # Nothing in the world is locked by "charged", so any real thing will do
      assert_equal "You can't use that there.", play(game = start.call, "use rod on banana")
      assert_equal "Zap.", play(game, "use rod on rug")
    end

    test "a hidden exit shows as soon as its flag is set, whatever sets it" do
      hidden = { "to" => "vault", "hidden" => true, "requires_flag" => "told", "reveal_msg" => "A crack in the wall." }
      game = game_with_exit(hidden)

      assert_not_includes play(game, "look"), "Exits"
      assert_equal "You can't go that way.", play(game, "north")

      game.set_flag("told", true)
      assert_includes play(game, "look"), "A crack in the wall.\n\nExits: NORTH"
      assert_includes play(game, "north"), "Vault"
    end

    private

      def game_with_exit(exit_def, inventory: [])
        roll = { "dc" => 1, "dice" => "1d20", "on_success" => { "message" => "Click.", "unlocks_exit" => { "direction" => "north" } },
                 "on_failure" => { "message" => "No." } }
        world = build_world(
          rooms: { "hall" => { "name" => "Hall", "description" => "Dusty.", "exits" => { "north" => exit_def } },
                   "vault" => { "name" => "Vault", "description" => "Shiny.", "exits" => { "south" => "hall" } } },
          items: { "key" => { "name" => "Key", "keywords" => ["key"] },
                   "pick" => { "name" => "Lockpick", "keywords" => ["pick"], "dice_roll" => roll } }
        )
        build_game(world_data: world, player_state: player_state_in("hall", inventory: inventory))
      end
  end
end
