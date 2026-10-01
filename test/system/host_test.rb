# frozen_string_literal: true

require "application_system_test_case"

class HostTest < ApplicationSystemTestCase
  setup do
    sign_in_as(users(:owner))
  end

  test "start a solo game from a world page" do
    visit world_path(worlds(:qa_test_world))
    click_on "New game"
    click_on "Start playing"

    assert_selector ".terminal-input"
    assert_text "QA Test World"
    game = Game.order(:id).last
    assert game.solo?
    assert_equal "Game 2", game.name
    assert game.game_user(users(:owner)).present?, "the player who starts a game is seated in it"
  end

  test "start a game with friends and find the invite link" do
    visit new_world_game_path(worlds(:qa_test_world))
    find("label", text: "With friends").click
    fill_in "game[max_players]", with: 3
    fill_in "game[name]", with: "Spelunking"
    click_on "Start playing"

    assert_selector ".terminal-input"
    game = Game.find_by!(name: "Spelunking")
    assert_equal 3, game.max_players
    assert game.accepting_players?

    click_on "Players"
    assert_text "1 of 3 seated"
    click_on "Invite link"
    assert_field "invite-link", with: join_link_url(id: game.uuid)
  end

  test "delete a game from the world page removes the row" do
    game = games(:classic_open)

    visit world_path(worlds(:qa_test_world))
    assert_text game.name

    accept_confirm do
      within "##{ActionView::RecordIdentifier.dom_id(game)}" do
        click_on "Delete"
      end
    end

    assert_no_text game.name
    assert_nil Game.find_by(id: game.id)
  end

  test "start the game via terminal command" do
    visit game_url(id: games(:classic_open).uuid)
    find(".terminal-input").click
    find(".terminal-input").send_keys("look", :return)
    assert_text "Town Square"
  end

  test "mute all players" do
    visit game_url(id: games(:classic_open).uuid)
    click_on "Players"
    click_on "Mute all"
    assert_selector "input[value='Mute all']"
  end
end
