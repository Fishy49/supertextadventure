# frozen_string_literal: true

require "application_system_test_case"

class LobbyTest < ApplicationSystemTestCase
  test "a world page lists other players' games with an open seat" do
    sign_in_as(users(:player1))
    visit world_path(worlds(:qa_test_world))
    assert_text "Classic Open Game"
    assert_link "Take a seat"
  end

  test "take a seat in a friend's game through the invite link" do
    sign_in_as(users(:player1))
    visit join_link_url(id: games(:classic_open).uuid)
    assert_text "invited you to a game"
    fill_in "Your character's name", with: "Adventurer"
    click_on "Take a seat"
    assert_current_path game_path(id: games(:classic_open).uuid)
    assert_text "QA Test World"
  end

  test "the host sees the invite link and the seats" do
    sign_in_as(users(:owner))
    visit game_lobby_path(id: games(:classic_open).uuid)
    assert_field "invite-link", with: join_link_url(id: games(:classic_open).uuid)
    assert_text "1 of 4 seated"
    assert_text "Open seat"
  end
end
