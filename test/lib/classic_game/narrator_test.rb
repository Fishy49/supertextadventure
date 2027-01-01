# frozen_string_literal: true

require "test_helper"

module ClassicGame
  class NarratorTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      cellar = { "name" => "Cellar", "description" => "Damp.", "items" => ["rope"],
                 "exits" => { "up" => "hall", "west" => { "to" => "vault", "hidden" => true } } }
      @game = build_game(world_data: build_world(
        rooms: { "cellar" => cellar, "hall" => { "name" => "Hall", "description" => "Long.", "exits" => { "down" => "cellar" } },
                 "vault" => { "name" => "Vault", "description" => "Shiny.", "exits" => {} } },
        items: { "rope" => { "name" => "Rope" } }
      ))
    end

    test "the opening text does not give away hidden exits" do
      assert_includes opening, "Exits: UP\n"
    end

    test "the first room's welcome shows at the start, not on the way back" do
      @game.world["rooms"]["cellar"]["on_enter"] = { "type" => "message", "text" => "You wake up cold." }

      assert_includes opening, "Damp.\n\nYou wake up cold.\n\nYou see: Rope"
      assert_not_includes play(@game, "up", "down"), "You wake up cold."
    end

    test "a restart shows the same opening text" do
      play @game, "take rope", "up", "restart"

      assert_equal "=== GAME RESTARTED ===\n\n#{opening(build_game(world_data: @game.world))}", play(@game, "yes")
    end

    private

      def opening(game = @game)
        told([Engine.opening(game)])[:response]
      end
  end
end
