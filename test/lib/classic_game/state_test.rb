# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # The engine is a plain function: state and command in, state and answer out.
  class StateTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    SCRIPT = ["look", "attack ogre", "attack", "defend", "flee", "attack", "flee", "use pick", "roll", "north", "attack ogre",
              "attack", "flee", "attack", "defend", "attack", "flee"].freeze

    test "the same seed and commands give the same transcript" do
      assert_equal transcript(7), transcript(7)
      assert_operator (1..10).map { |seed| transcript(seed) }.uniq.size, :>, 5
    end

    test "a game can be written down and picked up again at any point" do
      SCRIPT.each_index do |index|
        state = start(7)
        first = answers(state, SCRIPT.take(index))
        reloaded = State.new(JSON.parse(state.data.to_json))

        assert_equal transcript(7), first + answers(reloaded, SCRIPT.drop(index))
      end
    end

    test "playing uses no database and no randomness of its own" do
      srand(1)
      expected = Random.rand
      srand(1)

      queries = 0
      ActiveSupport::Notifications.subscribed(->(_) { queries += 1 }, "sql.active_record") { transcript(7) }

      assert_equal 0, queries
      assert_equal expected, Random.rand
    end

    test "a command leaves the state it was given alone, and the world is never changed" do
      state = start(7)
      before = state.data.deep_dup

      results = SCRIPT.map { |text| Engine.execute(state: state, player_id: 1, command_text: text) }

      assert_equal before, state.data
      assert(results.all? { |result| result[:state].world == before["world_snapshot"] })
    end

    test "a command that fails gives back the state it was given" do
      state = start(7)
      state.world["items"]["pick"] = 5

      result = Engine.execute(state: state, player_id: 1, command_text: "use pick")

      assert_match(/Something went wrong/, told(result[:events])[:response])
      assert_same state, result[:state]
    end

    private

      def start(seed)
        roll = { "dc" => 10, "on_success" => { "message" => "Click." }, "on_failure" => { "message" => "Snap." } }
        world = build_world(
          rooms: { "den" => { "name" => "Den", "description" => "Dark.", "exits" => { "north" => "den" }, "creatures" => ["ogre"] } },
          items: { "pick" => { "name" => "Pick", "dice_roll" => roll } },
          creatures: { "ogre" => { "name" => "Ogre", "health" => 40, "attack" => 2, "hostile" => true } }
        )
        build_game(world_data: world, seed: seed, player_state: player_state_in("den", inventory: ["pick"], health: 100))
      end

      def transcript(seed)
        answers(start(seed), SCRIPT)
      end

      def answers(state, commands)
        commands.map { |text| play(state, text) }
      end
  end
end
