# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class SearchTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    Rails.root.glob("games/*.json").each do |file|
      test "#{file.basename} can be won and nobody can get stuck in it" do
        state = State.start(JSON.parse(file.read), seed: 1)
        report = Search.new(state).report

        assert_equal ["winnable", []], report.values_at("verdict", "dead_ends")
        assert_operator report["states"], :<, 1000, "keep this check fast"
        assert can_end_in_a_win?(state, report["win"]), "the whole game cannot be won with #{report['win']}"
      end
    end

    test "the win is the shortest one" do
      assert_equal ["take key", "go north"], search(north: { "to" => "vault", "requires" => "key" })["win"]
      assert_equal ["take key", "use key on north", "go north"], search(north: { "to" => "vault", "use_item" => "key" })["win"]
    end

    test "a goal behind a door whose key lies behind it cannot be reached" do
      report = search(north: { "to" => "vault", "requires" => "ring" })

      assert_equal "not winnable", report["verdict"]
      assert_not report.key?("win")
    end

    # Both used to be warnings of the linter, which guessed
    test "a key left behind at a one-way exit is a dead end" do
      { "requires" => ["take key", "go down", "go north"], "use_item" => ["take key", "go down", "use key on north", "go north"] }.each do |lock, win|
        report = search(down: "pit", pit: { "north" => { "to" => "vault", lock => "key" } })

        assert_equal ["winnable", win, [["go down"]]], report.values_at("verdict", "win", "dead_ends")
      end
      assert_empty search(down: "pit", pit: { "north" => { "to" => "vault", "requires" => "key" }, "up" => "hall" })["dead_ends"]
    end

    test "a key used up where something else needs it too is a dead end" do
      hag = { "name" => "Hag", "accepts_item" => "key", "sets_flag" => "fed" }
      shed = { "to" => "pit", "use_item" => "key", "consume_item" => true, "permanently_unlock" => true }
      report = search(east: shed, pit: { "west" => "hall" }, goal: { "flag" => "fed" }, npcs: { "hag" => hag })
      assert_equal [["take key", "give key to hag"], [["take key", "use key on east"]]], report.values_at("win", "dead_ends")

      shed["consume_item"] = false
      assert_empty search(east: shed, pit: { "west" => "hall" }, goal: { "flag" => "fed" }, npcs: { "hag" => hag })["dead_ends"]
    end

    test "an exit that opens for one passage can shut for good" do
      once = { "to" => "pit", "use_item" => "key", "consume_item" => true }
      report = search(east: once, pit: { "west" => "hall" }, goal: { "flag" => "rung" },
                      items: { "bell" => { "name" => "Bell", "takeable" => false, "on_use" => { "type" => "unlock", "sets_flag" => "rung" } } }, pit_items: ["bell"])

      assert_equal [["take key", "use key on east", "go east", "go west"]], report["dead_ends"]
    end

    test "a thing dropped out of reach, or shut away with its own key, is a dead end" do
      report = search(down: "pit", pit: { "north" => { "to" => "vault", "requires" => "gift" } },
                      npcs: { "hag" => { "name" => "Hag", "accepts_item" => "key", "gives_item" => "gift" } }, items: { "gift" => { "name" => "Gift" } })
      assert_includes report["dead_ends"], ["go down"]
      assert_equal "winnable", report["verdict"]

      chest = { "name" => "Chest", "takeable" => false, "is_container" => true, "locked" => true, "unlock_item" => "key", "contents" => ["gem"] }
      report = search(goal: { "item" => "gem" }, items: { "chest" => chest, "gem" => { "name" => "Gem" } }, hall: { "items" => ["chest"] })
      assert_equal [["take key", "open chest", "put key in chest", "close chest"]], report["dead_ends"]
    end

    test "dice fall both ways" do
      pick = { "name" => "Pick", "dice_roll" => { "dc" => 20, "consume_on" => "failure", "on_failure" => { "message" => "Snap!" },
                                                  "on_success" => { "message" => "Click.", "unlocks_exit" => { "direction" => "north" } } } }
      report = search(north: { "to" => "vault", "requires_flag" => "never" }, items: { "pick" => pick }, hall: { "items" => ["pick"] })

      assert_equal ["winnable", ["take pick", "use pick", "roll", "go north"]], report.values_at("verdict", "win")
      assert_equal [["take pick", "use pick", "roll"]], report["dead_ends"]
    end

    test "a fight is won if it can be, and losing it is an end but not a dead end" do
      wolf = { "name" => "Wolf", "health" => 12, "attack" => 2, "hostile" => true, "sets_flag_on_defeat" => "slain" }
      report = search(goal: { "flag" => "slain" }, creatures: { "wolf" => wolf })
      assert_equal ["winnable", ["attack wolf", "attack", "attack"], []], report.values_at("verdict", "win", "dead_ends")

      assert_equal "not winnable", search(goal: { "flag" => "slain" }, creatures: { "wolf" => wolf.merge("health" => 90) })["verdict"]
    end

    test "a player waits for those who patrol" do
      hag = { "name" => "Hag", "accepts_item" => "key", "sets_flag" => "fed",
              "movement" => { "type" => "patrol", "schedule" => [{ "room" => "pit", "duration" => 2 }, { "room" => "hall", "duration" => 1 }] } }
      report = search(goal: { "flag" => "fed" }, npcs: { "hag" => hag }, hall: { "npcs" => [] })

      assert_equal ["winnable", ["look", "look", "take key", "give key to hag"], []], report.values_at("verdict", "win", "dead_ends")
    end

    test "what was not searched to the end is not proven, whatever was found" do
      north = { "to" => "vault", "requires" => "key" }
      assert_equal ["not proven", "states"], search(north: north, limits: { states: 2 }).values_at("verdict", "stopped_by")
      assert_equal ["not proven", "depth"], search(north: north, limits: { depth: 1 }).values_at("verdict", "stopped_by")
      assert_equal ["not proven", "seconds"], search(north: north, limits: { seconds: 0 }).values_at("verdict", "stopped_by")

      found = search(north: "vault", down: "pit", pit: { "up" => "hall" }, limits: { depth: 1 })
      assert_equal ["not proven", ["go north"]], found.values_at("verdict", "win")
    end

    test "a world without a goal cannot be searched" do
      assert_equal({ "verdict" => "no goal" }, search(goal: nil))
    end

    test "what has no bearing on the goal is not played" do
      world = JSON.parse(Rails.root.join("games/the_tipsy_dragon.json").read)
      slice = Search::Slice.new(world)

      assert_equal %w[sticky_mug treasure_chest gold_pouch], slice.world["items"].keys
      assert_equal %w[barkeep philosophical_troll], slice.world["npcs"].keys
      assert_equal ["meaning of life"], slice.world.dig("npcs", "philosophical_troll", "dialogue", "topics").keys
      assert_not slice.fights?
      assert_equal JSON.parse(Rails.root.join("games/the_tipsy_dragon.json").read), world
    end

    private

      # A hall with a key and whoever is given, a pit, and a vault that is the goal
      def search(goal: { "room" => "vault" }, pit: {}, hall: {}, limits: {}, **world)
        people = world.slice(:npcs, :creatures).transform_values(&:keys).stringify_keys
        hall = { "exits" => world.slice(:north, :east, :down).stringify_keys, **people, **hall }
        hall["items"] = ["key", *hall["items"]]
        rooms = { "hall" => hall, "pit" => { "exits" => pit, "items" => world.fetch(:pit_items, []) }, "vault" => { "exits" => {}, "items" => ["ring"] } }
        world = build_world(rooms: rooms, items: { "key" => {}, "ring" => {}, **world.fetch(:items, {}) }, **world.slice(:npcs, :creatures))
        Search.new(build_game(world_data: world.merge("goal" => goal).compact), **limits).report
      end

      # Follows every way the dice can fall
      def can_end_in_a_win?(state, commands)
        states = [Search::LoadedDice.new(state.copy.data)]
        commands.each { |command| states = states.flat_map { |one| one.outcomes(1, command) }.uniq(&:data) }
        states.any? { |one| one.data["won"] }
      end
  end
end
