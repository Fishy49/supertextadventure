# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # Things with takeable: false, such as a lever on the wall, are used where they stand.
  class FixedObjectsTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      roll = { "dc" => 1, "consume_on" => "any", "on_success" => { "message" => "Snap." }, "on_failure" => { "message" => "No." } }
      hall = { "name" => "Hall", "description" => "Dusty.", "items" => %w[lever fountain wire lamp],
               "exits" => { "down" => { "to" => "cave", "hidden" => true } } }
      @game = build_game(world_data: build_world(
        rooms: { "hall" => hall, "cave" => { "name" => "Cave", "description" => "Dark.", "exits" => { "up" => "hall" } } },
        items: {
          "lever" => { "name" => "Lever", "takeable" => false, "reveals_exit" => { "direction" => "down", "message" => "Clunk!" } },
          "fountain" => { "name" => "Fountain", "takeable" => false, "consumable" => true, "on_use" => { "type" => "heal", "amount" => 2 } },
          "wire" => { "name" => "Wire", "takeable" => false, "dice_roll" => roll },
          "lamp" => { "name" => "Lamp", "on_use" => { "type" => "message", "text" => "It glows." } }
        }
      ))
    end

    test "a lever on the wall opens the passage" do
      assert_equal "Clunk!", play(@game, "use lever")
      assert_includes play(@game, "down"), "Cave"
      assert_equal "You don't have that item.", play(@game, "use lever")
    end

    test "a fixed thing that is used up leaves the room" do
      assert_includes play(@game, "use fountain"), "recover"
      play @game, "use wire", "roll"

      assert_equal %w[lever lamp], @game.room_state("hall")["items"]
    end

    test "a thing that can be taken still has to be carried to be used" do
      assert_equal "You don't have that item.", play(@game, "use lamp")
    end
  end
end
