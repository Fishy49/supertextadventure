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

    test "what is inside a box shows while the box is open" do
      play @game, "open box"
      assert_equal [{ "id" => "gem", "name" => "Gem" }], View.room(@game, "cellar")["items"].last["contents"]
    end
  end
end
