# frozen_string_literal: true

require "application_system_test_case"

class OnboardingTest < ApplicationSystemTestCase
  setup do
    json = JSON.parse(Rails.root.join("games/the_tipsy_dragon.json").read)
    World.find_or_create_by!(name: json.dig("meta", "name")) do |world|
      world.description = json.dig("meta", "description") || ""
      world.world_data = json
    end
  end

  test "new player sees onboarding game on the home page after login" do
    player = users(:player1)
    sign_in_as(player)

    assert_text "Continue"
    assert_text "#{player.username}'s First Adventure"
    assert_text "in The Tipsy Dragon"
  end

  test "onboarding game is playable" do
    sign_in_as(users(:player1))

    click_on "Player1 The User's First Adventure"
    assert_selector ".terminal-input"
    find(".terminal-input").click
    find(".terminal-input").send_keys("look", :return)
    assert_text "Cellar"
  end

  test "onboarding game is not created if player already has games" do
    player = users(:owner)
    sign_in_as(player)

    assert_text "Pick up where you left off"
    assert_no_text "First Adventure"
  end

  test "registration then login creates onboarding game" do
    token = SetupToken.create!

    visit user_activation_url(code: token.uuid)
    fill_in "Username", with: "newadventurer"
    fill_in "Password", with: "hunter2hunter2"
    fill_in "user[password_confirmation]", with: "hunter2hunter2"
    click_on "Register"

    assert_text "newadventurer is now registered for adventure."

    fill_in "username", with: "newadventurer"
    fill_in "password", with: "hunter2hunter2"
    click_on "Login"
    assert_text "Thou hath loggethed in!"

    assert_text "Continue"
    assert_text "newadventurer's First Adventure"
  end

  test "starting a game from a world page lands in the game" do
    sign_in_as(users(:owner))
    visit world_path(World.find_by!(name: "The Tipsy Dragon"))
    click_on "New game"
    click_on "Start playing"

    assert_text "The Tipsy Dragon"
    assert_selector ".terminal-input"
  end

  test "game page uses application layout with sidebar and terminal" do
    sign_in_as(users(:owner))
    visit game_url(id: games(:classic_open).uuid)

    assert_selector ".terminal-input"
    assert_selector "#sidebar-panel"
  end
end
