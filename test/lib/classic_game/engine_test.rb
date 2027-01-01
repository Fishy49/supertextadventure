# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class EngineTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    test "a defeated player is not attacked again while waiting to restart" do
      world = build_world(
        rooms: { "lair" => { "name" => "Lair", "description" => "Dark.", "exits" => {}, "creatures" => ["ogre"] } },
        creatures: { "ogre" => { "name" => "Ogre", "description" => "Big.", "health" => 50, "attack" => 100, "hostile" => true } }
      )
      game = build_game(world_data: world)
      user = FakeUser.new(1)

      # The ogre either strikes first and kills outright, or the player gets
      # the first swing and dies on the retaliation. Either way: dead.
      first = execute_engine(game, user, "look")
      first = execute_engine(game, user, "attack") unless game.player_state(1)["pending_restart"]
      assert_includes first[:response], "GAME OVER"
      assert game.player_state(1)["pending_restart"]

      second = execute_engine(game, user, "look")
      assert_equal "You are dead. Type RESTART to try again.", second[:response]
    end

    test "a dead player cannot act until they restart" do
      world = build_world(
        rooms: { "den" => { "name" => "Den", "description" => "Dark.", "exits" => { "north" => "vault" }, "items" => ["gem"] },
                 "vault" => { "name" => "Vault", "description" => "Shiny.", "exits" => {} } },
        items: { "gem" => { "name" => "Gem" },
                 "potion" => { "name" => "Potion", "on_use" => { "type" => "heal", "amount" => 10 } } }
      )
      dead = player_state_in("den", inventory: ["potion"], health: 0).merge("pending_restart" => true)
      game = build_game(world_data: world, player_state: dead)
      user = FakeUser.new(1)

      ["north", "take gem", "use potion", "help", "xyzzy"].each do |command|
        assert_equal "You are dead. Type RESTART to try again.", execute_engine(game, user, command)[:response]
      end
      assert_equal dead, game.player_state(1)

      execute_engine(game, user, "restart")
      execute_engine(game, user, "yes")
      assert_equal 10, game.player_state(1)["health"]
      assert_includes execute_engine(game, user, "north")[:response], "Vault"
    end

    test "a player who flees a hostile creature can walk away" do
      world = build_world(
        rooms: { "lair" => { "name" => "Lair", "description" => "Dark.", "exits" => { "north" => "field" }, "creatures" => ["ogre"] },
                 "field" => { "name" => "Field", "description" => "Green.", "exits" => {} } },
        creatures: { "ogre" => { "name" => "Ogre", "health" => 50, "attack" => 1, "hostile" => true } }
      )
      user = FakeUser.new(1)
      fight = { "active" => true, "creature_id" => "ogre", "creature_health" => 50, "round_number" => 1 }
      game = build_game(world_data: world, player_state: player_state_in("lair", health: 1000, combat: fight))

      fled = nil
      fled = execute_engine(game, user, "flee")[:response] until fled&.include?("You flee from combat!")
      assert_not_includes fled, "attacks you"
      assert_nil game.player_state(1)["combat"]

      assert_includes execute_engine(game, user, "north")[:response], "Field"
    end

    test "only the player who asked for a restart is asked to confirm it" do
      world = build_world(rooms: { "hall" => { "name" => "Hall", "description" => "Dusty.", "exits" => {}, "items" => ["gem"] } },
                          items: { "gem" => { "name" => "Gem" } })
      game = build_game(world_data: world)
      asker = FakeUser.new(1)
      other = FakeUser.new(2)
      execute_engine(game, other, "take gem")

      execute_engine(game, asker, "restart")
      assert_includes execute_engine(game, other, "look")[:response], "Hall"
      assert_includes execute_engine(game, other, "yes")[:response], "I don't understand"
      assert_equal ["gem"], game.player_state(2)["inventory"]

      assert_equal "Please answer YES or NO.", execute_engine(game, asker, "look")[:response]
      assert_includes execute_engine(game, asker, "no")[:response], "cancelled"
      assert_includes execute_engine(game, asker, "look")[:response], "Hall"

      execute_engine(game, asker, "restart")
      assert_includes execute_engine(game, asker, "yes")[:response], "GAME RESTARTED"
      assert_empty game.player_state(2)["inventory"]
    end
  end
end
