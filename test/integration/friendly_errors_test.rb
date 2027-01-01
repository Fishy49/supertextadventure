# frozen_string_literal: true

require "test_helper"

# Mistakes a player or owner can make that used to end in a server error.
class FriendlyErrorsTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Friday table", game_type: "chat", status: "open", max_players: 4, host: users(:owner))
  end

  test "joining a game twice just opens it" do
    log_in_as users(:player1)

    2.times do
      patch join_game_url(id: @game.uuid), params: { character_name: "Ann" }
      assert_redirected_to game_url(id: @game.uuid)
    end
    assert_equal 1, @game.game_users.count
  end

  test "joining without a name or a free seat says so" do
    log_in_as users(:player1)
    patch join_game_url(id: @game.uuid), params: {}
    assert_redirected_to tavern_url

    @game.update!(max_players: 0)
    patch join_game_url(id: @game.uuid), params: { character_name: "Ann" }
    assert_redirected_to tavern_url
    assert_equal I18n.t(:join_failed), flash[:notice]
  end

  test "a game name that is taken is refused with a message" do
    log_in_as users(:player1)

    post games_url, params: { game: { name: "Friday table", game_type: "chat" } }

    assert_response :unprocessable_content
    assert_includes response.body, "Name has already been taken"
  end

  test "a game whose players would start dead is refused with a message" do
    log_in_as users(:player1)

    post games_url, params: { game: { name: "Grim", game_type: "classic", starting_hp: 0 } }

    assert_response :unprocessable_content
    assert_includes response.body, "Starting hp must be greater than 0"
  end

  test "a world in use is not deleted and the page says why" do
    world = worlds(:qa_test_world)
    Game.create!(name: "Played", game_type: "classic", host: users(:player1), world: world)
    World.where.not(id: world.id).delete_all
    log_in_as users(:owner)

    assert_no_difference("World.count") { delete world_url(world) }
    follow_redirect!

    assert_includes response.body, "QA Test World is still used by"
  end

  test "a NUL character in a message is dropped" do
    log_in_as users(:owner)

    say @game, "hel\u0000lo"

    assert_equal "hello", @game.messages.last.content
  end
end
