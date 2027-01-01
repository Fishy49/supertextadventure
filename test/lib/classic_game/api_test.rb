# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class ApiTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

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
  end
end
