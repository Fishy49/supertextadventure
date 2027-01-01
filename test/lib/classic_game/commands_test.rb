# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # Ways of typing a command that the help, the docs or other games taught people.
  class CommandsTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      yard = { "name" => "Yard", "description" => "Open.", "items" => %w[hat coat well box], "exits" => {
        "north" => { "to" => "shed", "keywords" => ["door", "shop door"] },
        "west" => { "to" => "shed", "keywords" => ["hatch"], "hidden" => true }
      } }
      @game = build_game(world_data: build_world(
        rooms: { "yard" => yard, "shed" => { "name" => "Shed", "description" => "Dark.", "exits" => { "south" => "yard" } } },
        items: { "hat" => { "name" => "Hat" }, "coat" => { "name" => "Coat" }, "well" => { "name" => "Well", "takeable" => false },
                 "box" => { "name" => "Box", "is_container" => true, "takeable" => false },
                 "bag" => { "name" => "Bag", "is_container" => true, "starts_closed" => false } }
      ))
    end

    test "an exit can be named instead of its direction" do
      ["go door", "go to the shop door", "enter door", "go through the door"].each do |command|
        assert_includes play(@game, command), "Shed", command
        play @game, "south"
      end
      assert_equal "You can't go that way.", play(@game, "go hatch")
      assert_equal "Go where?", play(@game, "go")
    end

    test "take all takes what can be taken" do
      assert_equal "You take the Hat.\nYou take the Coat.", play(@game, "take all")
      assert_equal %w[well box], @game.room_state("yard")["items"]
      assert_equal "There is nothing here to take.", play(@game, "get everything")
    end

    test "put moves a carried thing into an open container" do
      play @game, "take hat"

      assert_equal "You don't have that.", play(@game, "put coat in box")
      assert_equal "You can't put anything in that.", play(@game, "put hat in well")
      assert_equal "It's closed.", play(@game, "put hat in the box")
      assert_equal "You put the Hat in the Box.", play(@game, "open box", "put the hat into the box")
      assert_empty @game.player_state(1)["inventory"]
      assert_includes play(@game, "examine box"), "Hat"
      assert_equal "You take the Hat.", play(@game, "pick up the hat from the box")
      assert_equal "You drop the Hat.", play(@game, "put down hat")
      assert_equal "Put what in what?", play(@game, "put hat")
    end

    test "a container cannot go inside itself" do
      @game.update_player_state(1, player_state_in("yard", inventory: ["bag"]))

      assert_equal "You can't put anything in that.", play(@game, "put bag in bag")
    end

    test "punctuation at the end is ignored" do
      assert_includes play(@game, "look."), "Yard"
      assert_includes play(@game, "take hat!"), "You take the Hat."
      assert_includes play(@game, "?"), "Available commands"
    end

    test "save and quit explain that the game is always saved" do
      assert_includes play(@game, "save"), "saved after every command"
      assert_includes play(@game, "quit"), "saved after every command"
    end
  end
end
