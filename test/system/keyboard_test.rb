# frozen_string_literal: true

require "application_system_test_case"

class KeyboardTest < ApplicationSystemTestCase
  setup do
    sign_in_as(users(:owner))
  end

  test "the first Tab turns on keyboard mode and shows the key caps" do
    visit tavern_path
    assert_no_selector "html[data-keyboard='on']"
    assert_no_selector "kbd.key", visible: true

    find("body").send_keys(:tab)

    assert_selector "html[data-keyboard='on']"
    within("header") { assert_selector "kbd.key", text: "t", visible: true }
  end

  test "question mark opens the keys overlay and Escape closes it" do
    visit tavern_path
    find("h1", text: "Ye Olde Tavern").click
    find("body").send_keys("?")

    assert_selector "dialog#keys-overlay[open]"
    assert_text "Keys never fire while you are typing in a field."

    find("body").send_keys(:escape)
    assert_no_selector "dialog#keys-overlay[open]"
  end

  test "digits move the bar and Enter opens the row" do
    visit tavern_path
    find("h1", text: "Ye Olde Tavern").click
    find("body").send_keys("1")

    assert_equal "true", evaluate_script("document.activeElement.hasAttribute('data-keynav-item').toString()")
    first_card_href = evaluate_script("document.activeElement.querySelector('[data-keynav-primary]').getAttribute('href')")

    find("body").send_keys(:enter)
    assert_current_path first_card_href
  end

  test "letter hotkeys follow the nav" do
    visit setup_tokens_path
    find("h1", text: "Invites").click
    find("body").send_keys("t")
    assert_current_path tavern_path

    find("h1", text: "Ye Olde Tavern").click
    find("body").send_keys("i")
    assert_current_path setup_tokens_path

    find("h1", text: "Invites").click
    find("body").send_keys("h")
    assert_current_path home_path
  end

  test "keys stay quiet inside a field" do
    visit new_game_path
    fill_in "game[name]", with: "t"
    assert_current_path new_game_path
    assert_field "game[name]", with: "t"
  end

  test "the header shows the shell path and the footer shows the debug strip" do
    visit tavern_path
    within("header") { assert_selector ".shell-path .cwd", text: "tavern" }
    within("footer") do
      assert_text "env test"
      assert_selector "[data-debug-strip-target='cpu']"
      assert_text "user##{users(:owner).id}"
    end

    visit game_path(id: games(:classic_open).uuid)
    within("header") { assert_selector ".shell-path .cwd", text: "classic-open-game" }
    within("footer") { assert_text "game##{games(:classic_open).id}" }
  end
end
