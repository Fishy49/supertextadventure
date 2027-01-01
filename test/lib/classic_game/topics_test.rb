# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class TopicsTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    test "topics that only lead to each other are all open" do
      game = game_with(ann: { "king" => topic("The king.", "queen"), "queen" => topic("The queen.", "king"),
                              "echo" => topic("Echo.", "echo") })

      assert_includes play(game, "talk to ann about king"), "The king."
      assert_includes play(game, "talk to ann about queen"), "The queen."
      assert_includes play(game, "talk to ann about echo"), "Echo."
    end

    test "a topic behind another stays locked even when it leads back" do
      game = game_with(ann: { "news" => topic("The news.", "war"), "war" => topic("The war.", "spy"), "spy" => topic("The spy.", "war") })

      assert_includes play(game, "talk to ann about spy"), "wouldn't know"
      assert_includes play(game, "talk to ann about news", "talk to ann about spy"), "wouldn't know"
      assert_includes play(game, "talk to ann about war", "talk to ann about spy"), "The spy."
    end

    test "unlocking a topic with one character leaves another's locked" do
      topics = { "town" => topic("The town.", "secret"), "secret" => topic("The secret.") }
      game = game_with(ann: topics, bob: topics)

      play game, "talk to ann about town"

      assert_includes play(game, "talk to ann about secret"), "The secret."
      assert_includes play(game, "talk to bob about secret"), "wouldn't know"
    end

    test "a topic can have a keyword of more than one word" do
      game = game_with(ann: { "woods" => topic("The woods.").merge("keywords" => ["dark forest"]) })

      assert_includes play(game, "ask ann about the dark forest"), "The woods."
      assert_includes play(game, "ask ann about forest"), "The woods."
    end

    private

      def topic(text, *leads_to)
        { "text" => text, "leads_to" => leads_to }
      end

      def game_with(**characters)
        npcs = characters.to_h { |id, topics| [id.to_s, { "name" => id.to_s.capitalize, "dialogue" => { "topics" => topics } }] }
        build_game(world_data: build_world(
          rooms: { "inn" => { "name" => "Inn", "description" => "Warm.", "exits" => {}, "npcs" => npcs.keys } }, npcs: npcs
        ))
      end
  end
end
