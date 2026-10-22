# frozen_string_literal: true

require "application_system_test_case"

# The status line sits above the transcript: your room on the left, the turn
# and your health on the right. The tab title follows the room. Coming back
# to a game marks what arrived while you were away.
class StatusStripTest < ApplicationSystemTestCase
  test "the strip follows the player and the tab title follows the room" do
    visit dev_game_path
    find(".terminal-input").click

    within(".status-strip") do
      assert_text "Town Square"
      assert_text "turn 0"
      assert_text "/50 hp"
    end
    assert_title "Town Square - Super Text Adventure"

    find(".terminal-input").send_keys("go east", :return)
    within(".status-strip") do
      assert_text "The Tavern"
      assert_text "turn 1"
    end
    assert_title "The Tavern - Super Text Adventure"
  end

  test "coming back marks what arrived while you were away" do
    visit dev_game_path
    assert_selector ".status-strip"
    assert_no_text "Since you were away"

    game_id = find_by_id("game-messages")["data-transcript-game-id-value"]
    page.execute_script("localStorage.setItem('sta.seen.#{game_id}', '1')")
    visit current_path
    assert_text "Since you were away"
  end
end
