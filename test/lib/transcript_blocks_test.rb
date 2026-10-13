# frozen_string_literal: true

require "test_helper"

class TranscriptBlocksTest < ActiveSupport::TestCase
  ROOM = <<~TEXT
    === Town Square ===

    A bustling town square with cobblestone streets.

    You see: Rusty Key, Lantern

    Present: Town Crier

    Exits: EAST, WEST

    Type HELP for available commands.
  TEXT

  test "a room description becomes a title, narration, listings, exits and a hint" do
    blocks = TranscriptBlocks.parse(ROOM)

    assert_equal %i[title narration listing listing exits hint], blocks.map(&:role)
    assert_equal "Town Square", blocks[0].text
    assert_equal "A bustling town square with cobblestone streets.", blocks[1].text

    items = blocks[2]
    assert_equal "You see", items.label
    assert_equal ["Rusty Key", "Lantern"], items.names
    assert_equal ["examine rusty key", "examine lantern"], items.commands

    assert_equal ["talk to town crier"], blocks[3].commands

    exits = blocks[4]
    assert_equal %w[east west], exits.names
    assert_equal %w[east west], exits.commands

    assert_equal ["help"], blocks[5].commands
  end

  test "dialogue keeps the speaker, and topics become questions for that speaker" do
    text = "Town Crier says: \"Hear ye!\nThe tower is locked.\"\n\nYou could ask about: tavern, tower."
    blocks = TranscriptBlocks.parse(text)

    assert_equal %i[dialogue listing], blocks.map(&:role)
    assert_equal "Town Crier", blocks[0].speaker
    assert_equal "Hear ye!\nThe tower is locked.", blocks[0].quote
    assert_equal ["ask town crier about tavern", "ask town crier about tower"], blocks[1].commands
  end

  test "combat choices are clickable except the ones that need a word filled in" do
    text = "You strike the Giant Rat for 3 damage!\n\nWhat do you do? (ATTACK, DEFEND, FLEE, USE [item])"
    blocks = TranscriptBlocks.parse(text)

    assert_equal %i[combat choices], blocks.map(&:role)
    assert_equal ["attack", "defend", "flee", nil], blocks[1].commands

    blocks = TranscriptBlocks.parse("You strike first! What do you do?\nCommands: ATTACK, DEFEND, FLEE, USE [item]")
    assert_equal %i[narration choices], blocks.map(&:role)
    assert_equal "Commands:", blocks[1].label
    assert_equal ["attack", "defend", "flee", nil], blocks[1].commands
  end

  test "refusals and banners are marked, and the rest is narration" do
    blocks = TranscriptBlocks.parse("I don't understand 'xyzzy'. Type HELP for available commands.")
    assert_equal [:refusal], blocks.map(&:role)

    blocks = TranscriptBlocks.parse("=== GAME OVER ===\nYou have been defeated by the Giant Rat!\n\nType RESTART to try again.")
    assert_equal %i[banner narration hint], blocks.map(&:role)
    assert_equal "Game over", blocks[0].text
    assert_equal ["restart"], blocks[2].commands

    blocks = TranscriptBlocks.parse("The Town Guard heads toward the tavern.")
    assert_equal [:narration], blocks.map(&:role)
  end

  test "empty and nil content produce nothing" do
    assert_empty TranscriptBlocks.parse(nil)
    assert_empty TranscriptBlocks.parse("  \n\n ")
  end
end
