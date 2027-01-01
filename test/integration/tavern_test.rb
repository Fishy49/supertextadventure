# frozen_string_literal: true

require "test_helper"

class TavernTest < ActionDispatch::IntegrationTest
  TURBO = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  setup do
    @game = Game.create!(name: "Friday table", game_type: "chat", status: "open", host: users(:owner))
    log_in_as users(:owner)
  end

  test "editing a game saves it and opens it" do
    get edit_game_url(id: @game.uuid)
    assert_response :ok

    patch game_url(id: @game.uuid), params: { game: { name: "Saturday table" } }, headers: TURBO
    assert_redirected_to game_url(id: @game.uuid)
    assert_equal "Saturday table", @game.reload.name

    patch game_url(id: @game.uuid), params: { game: { name: games(:classic_open).name } }, headers: TURBO
    assert_response :unprocessable_content
    assert_includes response.body, "Name has already been taken"
  end

  test "deleting a game takes its card away" do
    delete game_url(id: @game.uuid), headers: TURBO

    assert_includes response.body, %(<turbo-stream action="remove" target="game_#{@game.id}">)
    assert_not Game.exists?(@game.id)
  end
end
