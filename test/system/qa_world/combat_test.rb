# frozen_string_literal: true

require "application_system_test_case"

module QaWorld
  class CombatTest < ApplicationSystemTestCase
    test "entering cave shows spider" do
      visit dev_game_path
      find(".terminal-input").click

      find(".terminal-input").send_keys("go south", :return)
      assert_text "The Cave"
      assert_text "Cave Spider"
    end

    test "attack cave_spider shows combat feedback" do
      visit dev_game_path
      find(".terminal-input").click

      find(".terminal-input").send_keys("go south", :return)
      assert_text "The Cave"

      find(".terminal-input").send_keys("attack spider", :return)
      assert_text "Cave Spider"
      assert_text "combat"
    end

    test "defeat spider drops shield and reveals passage" do
      visit dev_game_path
      find(".terminal-input").click

      defeat_spider

      assert_text "Iron Shield"
      assert_text "narrow passage"
    end

    test "go east in cave after killing spider enters alcove in one step" do
      visit dev_game_path
      find(".terminal-input").click

      defeat_spider

      find(".terminal-input").send_keys("go east", :return)
      assert_text "Secret Alcove"
    end

    test "look in cave after passage revealed shows passage description" do
      visit dev_game_path
      find(".terminal-input").click

      defeat_spider

      find(".terminal-input").send_keys("look", :return)
      assert_text "narrow passage"
      assert_selector ".t-exits .t-exit", text: "east"
    end

    test "flee exits combat" do
      visit dev_game_path
      find(".terminal-input").click

      find(".terminal-input").send_keys("go south", :return)
      assert_text "The Cave"

      find(".terminal-input").send_keys("attack spider", :return)
      assert_text "Cave Spider"

      # Try to flee (50% chance, retry up to 10 times)
      10.times do
        find(".terminal-input").send_keys("flee", :return)
        break if page.has_text?("flee from combat", wait: 1)
      end

      assert_text "flee"
    end

    private

      # Fight the spider to defeat. Dev game has 50 HP (spider deals max 5/round)
      # so the player cannot die. Grab the health potion first for extra safety.
      def defeat_spider
        find(".terminal-input").send_keys("take key", :return)
        assert_text "Rusty Key"

        find(".terminal-input").send_keys("go east", :return)
        assert_text "The Tavern"

        find(".terminal-input").send_keys("open chest", :return)
        assert_text "Health Potion"

        find(".terminal-input").send_keys("take potion", :return)
        assert_text "You take the Health Potion."

        # The square's banner is already on the page from the opening; wait for the second one.
        find(".terminal-input").send_keys("go west", :return)
        assert_selector ".t-title", text: "Town Square", count: 2

        find(".terminal-input").send_keys("go south", :return)
        assert_text "The Cave"

        find(".terminal-input").send_keys("attack spider", :return)
        assert_text "Cave Spider"

        10.times do
          find(".terminal-input").send_keys("attack", :return)
          break if page.has_text?("crumples", wait: 1)
        end

        assert_text "crumples"
      end
  end
end
