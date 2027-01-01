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
      first = execute_engine(game, user, "attack") unless game.dead?(1)
      assert_includes first[:response], "GAME OVER"
      assert game.dead?(1)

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
      dead = player_state_in("den", inventory: ["potion"], health: 0)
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
      game = build_game(world_data: world, player_state: player_state_in("lair", health: 1000, fighting: "ogre"))

      fled = nil
      fled = execute_engine(game, user, "flee")[:response] until fled&.include?("You flee from combat!")
      assert_not_includes fled, "attacks you"
      assert_nil game.player_state(1)["fighting"]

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

    test "asking for help, mistyping, saving and restarting take no turn" do
      patrol = { "type" => "patrol", "schedule" => [{ "room" => "lair", "duration" => 1 }, { "room" => "den", "duration" => 1 }] }
      ogre = { "name" => "Ogre", "health" => 50, "attack" => 1, "hostile" => true, "attack_condition" => { "moves" => 2 } }
      game = build_game(world_data: build_world(
        rooms: { "lair" => { "name" => "Lair", "description" => "Dark.", "exits" => {}, "creatures" => ["ogre"], "npcs" => ["cook"] },
                 "den" => { "name" => "Den", "description" => "Dark.", "exits" => {} } },
        creatures: { "ogre" => ogre }, npcs: { "cook" => { "name" => "Cook", "movement" => patrol } }
      ))

      replies = ["help", "lokk", "", "save", "quit", "restart", "no", "look"].map { |text| play(game, text) }
      assert_no_match(/attacks you|Cook leaves/, replies.join)
      assert_equal 1, game.turn_count

      assert_match(/Cook leaves/, play(game, "look"))
      assert game.player_state(1)["fighting"]
    end

    test "asking for help during a dice roll takes no turn either, and nobody attacks until it is rolled" do
      roll = { "dc" => 1, "on_success" => { "message" => "Click." }, "on_failure" => { "message" => "Snap." } }
      ogre = { "name" => "Ogre", "health" => 50, "attack" => 1, "hostile" => true, "attack_condition" => { "moves" => 2 } }
      game = build_game(world_data: build_world(
        rooms: { "lair" => { "name" => "Lair", "description" => "Dark.", "exits" => {}, "creatures" => ["ogre"] } },
        items: { "pick" => { "name" => "Pick", "dice_roll" => roll } }, creatures: { "ogre" => ogre }
      ), player_state: player_state_in("lair", inventory: ["pick"]))

      replies = ["use pick", "help", "help", "look", "roll"].map { |text| play(game, text) }

      assert_includes replies.last, "Click."
      assert_no_match(/attacks you/, replies.join)
      assert_equal 3, game.turn_count
      assert_match(/attacks you/, play(game, "look"))
    end

    test "using an item that has nothing to say still gets an answer" do
      game = build_game(world_data: build_world(
        rooms: { "hall" => { "name" => "Hall", "description" => "Dusty.", "exits" => {} } },
        items: { "sign" => { "name" => "Sign", "on_use" => { "type" => "message" } } }
      ), player_state: player_state_in("hall", inventory: ["sign"]))

      assert_equal "You use the Sign.", play(game, "use sign")
    end

    test "the goal is reached by a flag, a room or an item, and only once in a game" do
      bell = { "name" => "Bell", "on_use" => { "type" => "unlock", "sets_flag" => "rung" } }
      goals = { { "flag" => "rung" } => "use bell", { "room" => "hall" } => "north", { "item" => "gem" } => "take gem" }
      goals.each do |goal, winning|
        world = build_world(items: { "gem" => { "name" => "Gem" }, "bell" => bell.merge("takeable" => false) },
                            rooms: { "den" => { "name" => "Den", "description" => "Dark.", "exits" => { "north" => "hall" }, "items" => %w[gem bell] },
                                     "hall" => { "name" => "Hall", "description" => "Long.", "exits" => { "south" => "den" } } })
        game = build_game(world_data: world.merge("goal" => goal.merge("text" => "It is done.")))

        assert_not_includes play(game, "look"), "WON"
        assert_match(/\n\nIt is done\.\n\n=== YOU HAVE WON ===\z/, play(game, winning), goal)
        assert_not_includes play(game, "look"), "WON"
        play game, "restart", "yes"
        assert_includes play(game, winning), "=== YOU HAVE WON ==="
      end
    end

    test "a dead player in the goal's room has not reached it" do
      ogre = { "name" => "Ogre", "health" => 50, "attack" => 100, "hostile" => true }
      world = build_world(rooms: { "den" => { "name" => "Den", "description" => "Dark.", "exits" => {}, "creatures" => ["ogre"] } }, creatures: { "ogre" => ogre })
      game = build_game(world_data: world.merge("goal" => { "room" => "den" }), player_state: player_state_in("den", fighting: "ogre"))

      assert_not_includes play(game, "attack"), "WON"
    end

    test "two players cannot both kill the same creature" do
      game = two_players_fighting_a_rat

      assert_includes execute_engine(game, FakeUser.new(1), "attack")[:response], "drops: Coin"
      assert_includes execute_engine(game, FakeUser.new(2), "attack")[:response], "The Rat is gone. The fight is over."

      assert_equal ["coin"], game.room_state("cellar")["items"]
      assert_includes execute_engine(game, FakeUser.new(2), "look")[:response], "Cellar"
    end

    test "players who fight the same creature wear down the same health" do
      game = two_players_fighting_a_rat(health: 40)

      2.times { [1, 2].each { |id| execute_engine(game, FakeUser.new(id), "attack") } }

      assert_operator game.creature_health("rat"), :<=, 40 - (4 * 3)
      assert_match(/at #{(game.creature_health('rat') / 0.4).round}% health/,
                   execute_engine(game, FakeUser.new(2), "examine rat")[:response])
    end

    test "a wounded creature stays wounded when the player flees and comes back" do
      game = two_players_fighting_a_rat(health: 40)
      game.player_state(1)["health"] = 100

      play(game, "attack")
      wounded = game.creature_health("rat")
      play(game, "flee") while game.player_state(1)["fighting"]
      play(game, "attack rat")

      assert_operator wounded, :<, 40
      assert_equal wounded, game.creature_health("rat")
    end

    test "every death reads the same, and shows the blow that did it" do
      answers = (1..20).map do |seed|
        game = two_players_fighting_a_rat(health: 40, attack: 99, seed: seed)
        play(game, "attack")
      end

      assert(answers.all? { |answer| answer.match?(/retaliates for \d+ damage!\n\n=== GAME OVER ===\nYou have been defeated by the Rat!/) })
    end

    test "a patrolling creature stays while anyone is fighting it" do
      game = two_players_fighting_a_rat
      put_player(game, player_state_in("cellar"))

      3.times { execute_engine(game, FakeUser.new(1), "look") }

      assert_includes game.room_state("cellar")["creatures"], "rat"
    end

    private

      def two_players_fighting_a_rat(health: 1, attack: 1, seed: 42)
        patrol = { "type" => "patrol", "schedule" => [{ "room" => "cellar", "duration" => 1 }, { "room" => "attic", "duration" => 9 }] }
        world = build_world(
          rooms: { "cellar" => { "name" => "Cellar", "description" => "Damp.", "exits" => {}, "creatures" => ["rat"] },
                   "attic" => { "name" => "Attic", "description" => "Dry.", "exits" => {} } },
          items: { "coin" => { "name" => "Coin" } },
          creatures: { "rat" => { "name" => "Rat", "health" => health, "attack" => attack, "loot" => ["coin"], "movement" => patrol } }
        )
        game = build_game(world_data: world, seed: seed)
        [1, 2].each { |id| put_player(game, player_state_in("cellar", fighting: "rat"), id: id) }
        game
      end
  end
end
