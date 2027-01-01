# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # What one player is shown of the game.
  class ViewTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      exits = { "up" => "hall", "west" => { "to" => "vault", "hidden" => true, "reveal_msg" => "A crack in the wall." },
                "door" => { "to" => "vault", "use_item" => "key", "unlocked_msg" => "The door is ajar." } }
      @game = build_game(world_data: build_world(
        rooms: { "cellar" => { "name" => "Cellar", "description" => "Damp.", "items" => %w[rope box], "npcs" => ["cook"],
                               "creatures" => ["crow"], "exits" => exits },
                 "hall" => { "name" => "Hall", "description" => "Long.", "exits" => { "down" => "cellar" } },
                 "vault" => { "name" => "Vault", "description" => "Shiny.", "exits" => {} } },
        items: { "rope" => { "name" => "Rope", "description" => "Frayed." }, "gem" => { "name" => "Gem" },
                 "box" => { "name" => "Box", "is_container" => true, "contents" => ["gem"] } },
        npcs: { "cook" => { "name" => "Cook" } }, creatures: { "crow" => { "name" => "Crow", "health" => 4 } }
      ))
      @game.seat(1 => "Ann", 2 => "Bob")
    end

    test "the room: what is here, who is here and the exits a player knows of" do
      assert_equal({ "id" => "cellar", "name" => "Cellar", "description" => "Damp.",
                     "items" => [{ "id" => "rope", "name" => "Rope" }, { "id" => "box", "name" => "Box" }],
                     "npcs" => [{ "id" => "cook", "name" => "Cook" }], "creatures" => [{ "id" => "crow", "name" => "Crow" }],
                     "players" => [{ "id" => "2", "name" => "Bob" }],
                     "exits" => [{ "direction" => "up" }, { "direction" => "door" }] }, View.room(@game, "cellar", reader: 1))

      @game.reveal_exit("cellar", "west")
      @game.unlock_exit("cellar", "door")
      assert_equal [{ "direction" => "up" }, { "direction" => "west", "text" => "A crack in the wall." },
                    { "direction" => "door", "text" => "The door is ajar." }], View.room(@game, "cellar")["exits"]
    end

    test "the player: health, what they carry and what they are doing" do
      play @game, "take rope"
      view = View.of(@game, 1)

      assert_equal({ "status" => "free", "health" => 10, "max_health" => 10 }, view.slice("status", "health", "max_health", "fighting"))
      assert_equal [{ "id" => "rope", "name" => "Rope", "description" => "Frayed." }], view["inventory"]
      assert_equal View.room(@game, "cellar", reader: 1), view["room"]
      assert_equal view, JSON.parse(view.to_json)
    end

    test "what a player may do now" do
      play @game, "take rope", "open box"

      assert_equal({ "look" => [], "inventory" => [], "restart" => [], "go" => %w[up door], "examine" => %w[box rope gem cook crow],
                     "take" => %w[box gem], "drop" => ["rope"], "use" => ["rope"], "close" => ["box"], "put" => ["rope"],
                     "give" => ["rope"], "talk" => %w[cook crow], "attack" => ["crow"] }, View.of(@game, 1)["actions"])
    end

    test "in a fight, during a roll, when dead and when asked a question there is less to do" do
      player = @game.player_state(1)
      player["fighting"] = "crow"
      @game.wound("crow", 1)
      view = View.of(@game, 1)
      assert_equal({ "id" => "crow", "name" => "Crow", "health" => 75 }, view["fighting"])
      assert_equal %w[attack defend examine flee inventory look], view["actions"].keys.sort

      [[{ "pending_roll" => {} }, "rolling", %w[roll]], [{ "health" => 0 }, "dead", %w[restart]],
       [{ "confirming_restart" => true }, "confirming", %w[yes no]]].each do |change, status, actions|
        player.merge!(change)
        assert_equal [status, actions], [View.of(@game, 1)["status"], View.of(@game, 1)["actions"].keys]
      end
    end

    # Along both walkthroughs: the engine never answers that there is no such thing
    test "the engine takes every action that the view offers" do
      needs_more = %w[blocked locked use_on_what no_use_here put_what give_what]
      Rails.root.glob("games/*.json").each do |file|
        state = State.start(JSON.parse(file.read), seed: 1)
        Walkthrough.parse(file.sub_ext(".walkthrough.txt").read).select { |step| step.kind == :command }.each do |step|
          View.of(state, 1)["actions"].flat_map { |verb, ids| ids.any? ? ids.map { |id| "#{verb} #{id}" } : verb }.each do |action|
            refusal = Engine.execute(state: state, player_id: 1, command_text: action)[:events].find { |event| event["type"] == "refused" }
            assert_includes [nil, *needs_more], refusal&.fetch("reason"), "#{file.basename}, line #{step.line}: #{action}"
          end
          state = Engine.execute(state: state, player_id: 1, command_text: step.command)[:state]
        end
      end
    end

    test "what is inside a box shows while the box is open" do
      play @game, "open box"
      assert_equal [{ "id" => "gem", "name" => "Gem" }], View.room(@game, "cellar")["items"].last["contents"]
    end
  end
end
