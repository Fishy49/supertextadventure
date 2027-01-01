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
      game.update_player_state(1, player_state_in("hall", inventory: ["key"]))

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
