# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class ApiTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      hag = { "name" => "Hag", "accepts_item" => "coin", "sets_flag" => "paid" }
      wolf = { "name" => "Wolf", "health" => 5 }
      box = { "name" => "Box", "is_container" => true, "contents" => ["gem"] }
      world = build_world(npcs: { "hag" => hag }, creatures: { "wolf" => wolf },
                          items: { "coin" => { "name" => "Coin" }, "gem" => { "name" => "Gem" }, "box" => box, "tree" => { "name" => "Tree", "takeable" => false } },
                          rooms: { "den" => { "name" => "Den", "description" => "Dark.", "exits" => { "down" => "pit" }, "items" => %w[coin box tree], "npcs" => ["hag"], "creatures" => ["wolf"] },
                                   "pit" => { "name" => "Pit", "description" => "Deep.", "exits" => {} } })
      @game = build_game(world_data: world.merge("goal" => { "flag" => "paid", "text" => "Debt settled." }))
      @game.seat(1 => "Ann", 2 => "Bob", 3 => "Cid")
      @game.player_state(3)["current_room"] = "pit"
    end

    test "view is what the player sees and can do" do
      assert_equal View.of(@game, 1), Api.view(@game, 1)
    end

    test "act plays one command and gives what this player may know of it, and the new view" do
      @game.world["npcs"]["hag"]["movement"] = { "type" => "patrol", "schedule" => [{ "room" => "den", "duration" => 0 }, { "room" => "pit" }] }
      result = Api.act(@game, 1, "down")

      assert_equal %w[left arrived looked npc_left npc_arrived], result[:events].pluck("type")
      assert_equal %w[left arrived looked npc_arrived], result[:answer]["events"].pluck("type")
      assert_equal Api.view(result[:state], 1), result[:answer]["view"]
      assert_equal "den", @game.player_state(1)["current_room"]
      assert_equal result[:answer], JSON.parse(result[:answer].to_json)

      assert_equal ["refused"], Api.act(@game, 1, "fly")[:answer]["events"].pluck("type")
    end

    test "a game master heals and hurts" do
      assert_proposed({ "do" => "hurt", "player" => 1, "amount" => 3 }, ["health_changed"])
      assert_equal 7, @game.player_state(1)["health"]
      assert_proposed({ "do" => "heal", "player" => "1", "amount" => 9 }, ["health_changed"])
      assert_equal 10, @game.player_state(1)["health"]
      assert_proposed({ "do" => "hurt", "player" => 2, "amount" => 50 }, %w[health_changed died],
                      "Bob has died!", "=== GAME OVER ===\nYou have died!\n\nType RESTART to try again.", "")
    end

    test "a game master moves things, people and creatures, and the players there see it" do
      assert_proposed({ "do" => "move", "item" => "coin", "player" => 1 }, %w[vanished received],
                      "The Coin is gone.\n\nYou now have the Coin.", "The Coin is gone.\n\nAnn now has the Coin.", "")
      assert_equal ["coin"], @game.player_state(1)["inventory"]
      assert_proposed({ "do" => "move", "item" => "gem", "room" => "pit" }, ["appeared"], "", "", "The Gem appears.")
      assert_proposed({ "do" => "move", "creature" => "wolf", "room" => "pit" }, %w[npc_left npc_arrived],
                      "The Wolf leaves.", "The Wolf leaves.", "The Wolf arrives.")
      assert_equal [["gem"], ["wolf"]], @game.room_state("pit").values_at("items", "creatures")
      assert_empty @game.contents("box")
    end

    test "a game master speaks as the narrator, and sets a flag that no player is told of" do
      assert_proposed({ "do" => "say", "text" => "Thunder rolls." }, ["narrated"], *(["Thunder rolls."] * 3))
      @game.world["rooms"]["den"]["exits"]["up"] = { "to" => "pit", "requires_flag" => "storm" }
      assert_proposed({ "do" => "set_flag", "flag" => "storm" }, ["flag_set"], "", "", "")
      assert @game.get_flag("storm")
      assert_proposed({ "do" => "set_flag", "flag" => "storm", "value" => false }, ["flag_set"])
      assert_proposed({ "do" => "set_flag", "flag" => "paid" }, %w[flag_set won], *(["Debt settled.\n\n=== YOU HAVE WON ==="] * 3))
    end

    test "a change that does not fit the world is refused, with the reason" do
      @game.player_state(2)["fighting"] = "wolf"
      { { "do" => "dance" } => "unknown_change", "dance" => "unknown_change",
        { "do" => "heal", "player" => 9, "amount" => 1 } => "no_such_player", { "do" => "heal", "player" => 1, "amount" => "lots" } => "bad_amount",
        { "do" => "hurt", "player" => 1, "amount" => -1 } => "bad_amount", { "do" => "heal", "player" => 1, "amount" => 1 } => "nothing_changes",
        { "do" => "move", "item" => "sword", "room" => "pit" } => "no_such_thing", { "do" => "move", "room" => "pit" } => "no_such_thing",
        { "do" => "move", "item" => "coin", "room" => "moon" } => "no_such_room", { "do" => "move", "item" => "coin" } => "no_such_room",
        { "do" => "move", "npc" => "hag", "player" => 1 } => "no_such_room", { "do" => "move", "item" => "coin", "player" => 9 } => "no_such_player",
        { "do" => "move", "item" => "tree", "player" => 1 } => "cannot_take", { "do" => "move", "creature" => "wolf", "room" => "pit" } => "in_a_fight",
        { "do" => "set_flag", "flag" => "payd" } => "no_such_flag", { "do" => "set_flag", "flag" => "paid", "value" => "x" } => "bad_value",
        { "do" => "set_flag", "flag" => "paid", "value" => false } => "nothing_changes", { "do" => "say", "text" => " " } => "no_text" }.each do |change, reason|
        assert_refused change, reason
      end
    end

    test "a thing that is used up does not come back" do
      play @game, "take coin", "give coin to hag"

      assert_refused({ "do" => "move", "item" => "coin", "room" => "den" }, "not_in_play")
    end

    test "a change that puts the goal out of reach is refused" do
      assert_refused({ "do" => "move", "item" => "coin", "room" => "pit" }, "goal_lost")
      @game.world["rooms"]["pit"]["exits"]["up"] = "den"
      assert_proposed({ "do" => "move", "item" => "coin", "room" => "pit" }, %w[vanished appeared])
    end

    test "check says whether a world is valid, what is wrong with it and whether it can be won" do
      world = JSON.parse(Rails.root.join("test/fixtures/files/worlds/valid/goal_is_a_room.json").read)
      assert_equal({ "valid" => true, "problems" => [], "goal" => { "verdict" => "winnable", "win" => ["go north"], "dead_ends" => [], "states" => 2 } },
                   Api.check(world).tap { |answer| answer["goal"].delete("seconds") })
      assert_equal "no goal", Api.check(world.except("goal"))["goal"]["verdict"]

      world["rooms"]["hall"]["exits"]["up"] = "attic"
      answer = Api.check(world)
      assert_equal [false, ["ref.missing"], nil], [answer["valid"], answer["problems"].pluck("code"), answer["goal"]]
      assert_equal answer, JSON.parse(answer.to_json)
    end

    private

      # Carries the new state over, and compares what Ann, Bob and Cid read
      def assert_proposed(change, types, *stories)
        result = Api.propose(@game, change)
        assert_equal types, result[:events].pluck("type"), change
        assert_equal({ "events" => result[:events] }, JSON.parse(result[:answer].to_json))
        assert_equal(stories, [1, 2, 3].map { |id| told(result[:events], id)[:response] }) if stories.any?
        @game.data.replace(result[:state].data)
      end

      def assert_refused(change, reason)
        before = @game.data.to_json
        result = Api.propose(@game, change)
        assert_equal [["refused", reason]], result[:events].map { |event| event.values_at("type", "reason") }, change
        assert_equal before, result[:state].data.to_json
        assert_equal(["", "", ""], [1, 2, 3].map { |id| told(result[:events], id)[:response] })
      end
  end
end
