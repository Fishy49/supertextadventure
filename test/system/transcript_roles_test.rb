# frozen_string_literal: true

require "application_system_test_case"

# The transcript gives the engine's plain text roles: a room name is a title,
# a guard's line is speech, and exits and things in the room are words you
# can click to type the command.
class TranscriptRolesTest < ApplicationSystemTestCase
  test "a room reads as a room, and its exits and things are commands" do
    visit dev_game_path
    find(".terminal-input").click

    assert_selector ".t-title", text: "Town Square"
    assert_selector ".t-listing .t-noun", text: "Town Crier"
    assert_selector ".t-exits .t-exit", text: "east"

    all(".t-exit", text: "east").last.click
    assert_selector ".player-message", text: "east"
    assert_selector ".t-title", text: "The Tavern"

    all(".t-exit", text: "west").last.click
    assert_selector ".t-title", text: "Town Square", count: 2

    all(".t-noun", text: "Town Crier").last.click
    assert_selector ".player-message", text: "talk to town crier"
    assert_selector ".t-dialogue .t-speaker", text: "Town Crier says:"
  end
end
