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
    state = game.state
    state.player_state(seat.user_id)["health"] = 3
    game.update!(game_state: state.data)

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

    assert_equal ["rusty_key"], game.reload.state.player_state(users(:player1).id)["inventory"]
  end

  test "the engine's answer is only shown to the player who typed the command" do
    game = create_game
    game.game_users.create!(user: users(:player2), character_name: "Bob")

    shared = capture_turbo_stream_broadcasts([game, :messages]) { say game, "take rusty key" }
    assert_equal(["Player1 The User /> take rusty key"], shared.map { |b| b.text.squish })
    mine = capture_turbo_stream_broadcasts([game, :messages, users(:player1).id]) { say game, "take rusty key" }
    assert_equal(["You don't see that here."], mine.map { |b| b.text.squish })

    assert_includes messages_shown(game), "You take the Rusty Key."
    log_in_as users(:player2)
    assert_includes messages_shown(game), "Player1 The User /> take rusty key"
    assert_not_includes messages_shown(game), "You take the Rusty Key."
  end

  test "players in the same room see what a player does, players elsewhere do not" do
    game = create_game
    [[:player2, "Bob"], [:player3, "Cid"]].each { |user, name| game.game_users.create!(user: users(user), character_name: name) }
    log_in_as users(:player3)
    say game, "south"
    log_in_as users(:player1)
    say game, "take rusty key"

    seen = "Player1 The User takes the Rusty Key."
    assert_not_includes messages_shown(game), seen
    log_in_as users(:player2)
    assert_includes messages_shown(game), seen
    log_in_as users(:player3)
    assert_not_includes messages_shown(game), seen
  end

  test "everyone is told when the game restarts" do
    game = create_game
    game.game_users.create!(user: users(:player2), character_name: "Bob")

    say game, "restart"
    say game, "yes"

    log_in_as users(:player2)
    assert_includes messages_shown(game), "GAME RESTARTED"
  end

  private

    # What a player reads on the game page and behind "Load More Messages".
    def messages_shown(game)
      get game_url(id: game.uuid)
      page = response.parsed_body.css("#message-content-wrapper").text
      get messages_url(game_id: game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      (page + response.body).squish
    end

    def create_game(**attributes)
      name = "Game #{SecureRandom.hex(4)}"
      post games_url, params: { game: { name: name, game_type: "classic", status: "open", max_players: 4,
                                        world_id: worlds(:qa_test_world).id, **attributes } }
      Game.find_by!(name: name)
    end
end
