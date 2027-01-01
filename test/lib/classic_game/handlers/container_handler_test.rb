# frozen_string_literal: true

require "test_helper"

module ClassicGame
  module Handlers
    class ContainerHandlerTest < ActiveSupport::TestCase
      include ClassicGameTestHelper

      WORLD = {
        "meta" => { "starting_room" => "hall" },
        "rooms" => { "hall" => { "name" => "Hall", "description" => "Dusty.", "exits" => {}, "items" => %w[chest crate] } },
        "items" => {
          "chest" => { "name" => "Chest", "is_container" => true, "takeable" => false, "contents" => %w[gold silver] },
          "crate" => { "name" => "Crate", "is_container" => true, "takeable" => false, "starts_closed" => false,
                       "contents" => %w[apple pear] },
          "gold" => { "name" => "Gold" }, "silver" => { "name" => "Silver" },
          "apple" => { "name" => "Apple" }, "pear" => { "name" => "Pear" }
        }
      }.freeze

      test "closing a container does not refill it" do
        game = build_game(world_data: WORLD)

        play game, "open chest", "take gold", "close chest"

        assert_equal "You open the Chest.\n\nInside you see: Silver", play(game, "open chest")
        assert_equal "You don't see that here.", play(game, "take gold")
      end

      test "a carried bag gives up what is in it" do
        world = WORLD.deep_dup
        world["items"]["bag"] = { "name" => "Bag", "is_container" => true, "starts_closed" => false, "contents" => ["pouch"] }
        world["items"]["pouch"] = { "name" => "Pouch", "is_container" => true, "starts_closed" => false, "contents" => ["coin"] }
        world["items"]["coin"] = { "name" => "Coin" }
        world["rooms"]["hall"]["items"] << "bag"

        game = build_game(world_data: world)
        assert_equal "You take the Coin.", play(game, "take bag", "take coin")
        assert_equal %w[bag coin], game.player_state(1)["inventory"]
        assert_equal "You don't see that here.", play(game, "take coin")
        assert_equal "You don't see that here.", play(game, "close bag", "take pouch")
      end

      test "a container that starts open stays open after a take" do
        game = build_game(world_data: WORLD)

        play game, "take apple"

        assert_equal "You take the Pear.", play(game, "take pear")
      end
    end
  end
end
