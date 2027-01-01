# frozen_string_literal: true

module ClassicGame
  # A game is a function: state and command in, new state and answer out. The
  # given state is left alone, so a command that fails changes nothing.
  module Engine
    # A restart starts over in latest_world, if there is a newer one.
    def self.execute(state:, player_id:, command_text:, latest_world: state.world)
      new_state = state.copy
      Turn.new(state: new_state, player_id: player_id).play(command_text, latest_world).merge(state: new_state)
    rescue StandardError => e
      Rails.logger.error("ClassicGame::Engine error: #{e.full_message(highlight: false)}")
      { success: false, response: "Something went wrong: #{e.message}", state: state }
    end
  end
end
