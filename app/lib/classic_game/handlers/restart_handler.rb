# frozen_string_literal: true

module ClassicGame
  module Handlers
    class RestartHandler < BaseHandler
      def handle(_command)
        # The flag is on the player, so only the one who asked can confirm
        player["confirming_restart"] = true

        success("Restart the game for everyone? All progress will be lost! Continue? (YES/NO)")
      end
    end
  end
end
