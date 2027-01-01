# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

# Classic games through the web: real requests, real database, real job.
class ClassicGameWebTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  setup { log_in_as users(:player1) }

  test "whoever creates a classic game can play it" do
    game = create_game

    say game, "look"

    assert_includes game.messages.latest.first.content, "Town Square"
  end

  test "the sidebar of a host who plays shows their new health" do
    game = create_game
    seat = game.game_user(users(:player1))
    game.update_player_state(seat.user_id, game.player_state(seat.user_id).merge("health" => 3))

    broadcasts = capture_turbo_stream_broadcasts([game, :host_players]) { say game, "look" }

    assert(broadcasts.any? { |b| b["target"] == "game_user_#{seat.id}" && b.to_s.include?("(3/10)") })
  end

  test "a player cannot confirm another player's restart" do
    game = create_game
    say game, "take rusty key"
    say game, "restart"

    game.game_users.create!(user: users(:player2), character_name: "Bob")
    log_in_as users(:player2)
    say game, "yes"

    assert_equal ["rusty_key"], game.reload.player_state(users(:player1).id)["inventory"]
  end

  private

    def create_game(**attributes)
      name = "Game #{SecureRandom.hex(4)}"
      post games_url, params: { game: { name: name, game_type: "classic", status: "open", max_players: 4,
                                        world_id: worlds(:qa_test_world).id, created_by: users(:player1).id,
                                        **attributes } }
      Game.find_by!(name: name)
    end
end
