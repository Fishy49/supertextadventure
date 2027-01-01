# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # Which thing the player means, when several could fit.
  class FindingThingsTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    WORLD = {
      "meta" => { "starting_room" => "gate" },
      "rooms" => {
        "yard" => { "name" => "Yard", "description" => "Open.", "exits" => {}, "npcs" => ["first_guard"], "creatures" => ["first_rat"] },
        "gate" => { "name" => "Gate", "description" => "Tall.", "exits" => {}, "npcs" => ["second_guard"],
                    "creatures" => ["second_rat"], "items" => ["brass_key"] }
      },
      "items" => {
        "brass_key" => { "name" => "Brass Key", "keywords" => ["key"] },
        "iron_key" => { "name" => "Iron Key", "keywords" => ["key"], "on_use" => { "type" => "message", "text" => "Iron sparks." } }
      },
      "npcs" => {
        "first_guard" => { "name" => "Guard Ann", "keywords" => ["guard"], "dialogue" => { "greeting" => "I am Ann." } },
        "second_guard" => { "name" => "Guard Bob", "keywords" => ["Guard"], "dialogue" => { "greeting" => "I am Bob." },
                            "accepts_item" => "iron_key" }
      },
      "creatures" => {
        "first_rat" => { "name" => "Grey Rat", "keywords" => ["rat"], "health" => 9, "attack" => 1 },
        "second_rat" => { "name" => "Black Rat", "keywords" => ["rat"], "health" => 9, "attack" => 1 }
      }
    }.freeze

    setup do
      @game = build_game(world_data: WORLD.deep_dup, player_state: player_state_in("gate", inventory: ["iron_key"]))
    end

    test "talking and attacking pick the one in the room" do
      assert_includes play(@game, "talk to guard"), "I am Bob."
      assert_includes play(@game, "attack rat"), "You engage the Black Rat"
    end

    test "using, giving and dropping pick the one you carry" do
      assert_equal "Iron sparks.", play(@game, "use key")
      assert_includes play(@game, "give key to guard"), "accepts the Iron Key"

      @game.update_player_state(1, player_state_in("gate", inventory: ["iron_key"]))
      assert_equal "You drop the Iron Key.", play(@game, "drop key")
    end

    test "taking picks the one you do not carry yet" do
      assert_equal "You take the Brass Key.", play(@game, "take key")
    end

    test "using, giving or dropping one of two equal items keeps the other" do
      world = build_world(
        rooms: { "barn" => { "name" => "Barn", "description" => "Hay.", "exits" => {}, "items" => %w[apple apple basket], "npcs" => ["cook"] } },
        items: { "apple" => { "name" => "Apple", "consumable" => true, "on_use" => { "type" => "heal", "amount" => 1 } },
                 "basket" => { "name" => "Basket", "is_container" => true, "starts_closed" => false, "takeable" => false,
                               "contents" => %w[apple apple] } },
        npcs: { "cook" => { "name" => "Cook", "accepts_item" => "apple" } }
      )
      game = build_game(world_data: world)
      carried = -> { game.player_state(1)["inventory"].size }

      play game, "take apple"
      assert_equal %w[apple basket], game.room_state("barn")["items"]
      play game, "take apple", "take apple"
      assert_equal ["apple"], game.container_contents("basket")
      assert_equal 3, carried.call

      play game, "use apple"
      assert_equal 2, carried.call
      play game, "give apple to cook"
      assert_equal 1, carried.call
      play game, "take apple", "drop apple"
      assert_equal 1, carried.call
    end
  end
end
