# frozen_string_literal: true

require "application_system_test_case"

class TavernTest < ApplicationSystemTestCase
  test "the home page shows the continue list and both doors" do
    sign_in_as(users(:owner))

    assert_text "Continue"
    assert_text "Friday night"
    assert_text "Classic Open Game"
    click_on "Browse worlds"
    assert_text "QA Test World"
  end

  test "open a table through the wizard and land on its table page" do
    sign_in_as(users(:owner))
    visit tavern_path
    click_on "Open a table"

    fill_in "game[name]", with: "Goblin brunch"
    fill_in "game[description]", with: "Eggs, mead, and an ambush."
    click_on "Next: seats"
    fill_in "game[max_players]", with: 5
    find("label", text: "Anyone in the tavern").click
    click_on "Next: house rules"
    click_on "Open the table"

    assert_text "Goblin brunch"
    assert_text "0 of 5 seated"
    assert_text "listed in the tavern"
    game = Game.find_by!(name: "Goblin brunch")
    assert game.chat?
    assert game.listed?
    assert_field "invite-link", with: join_link_url(id: game.uuid)
  end

  test "the tavern lists only tables, in sections" do
    sign_in_as(users(:owner))
    visit tavern_path

    assert_text "Your tables"
    assert_text "Friday night"
    assert_text "Tomb of the Serpent Kings"
    assert_no_text "Classic Open Game"
  end

  test "a guest takes a seat through the invite link" do
    sign_in_as(users(:player1))
    visit join_link_url(id: games(:one).uuid)

    assert_text "invited you to a table"
    fill_in "Your character's name", with: "Pip"
    click_on "Take a seat"
    assert_current_path game_path(id: games(:one).uuid)
  end

  test "a closed table turns guests away" do
    sign_in_as(users(:player1))
    visit join_link_url(id: games(:two).uuid)

    assert_text "closed to newcomers"
    assert_no_button "Take a seat"
  end
end
