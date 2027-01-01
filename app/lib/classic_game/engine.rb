# frozen_string_literal: true

module ClassicGame
  # A game is a function: state and command in, new state and events out. The
  # given state is left alone, so a command that fails changes nothing.
  module Engine
    # What everyone reads when a game begins, and again after a restart
    def self.opening(state, **facts)
      room_id = state.starting_room
      Event.build(state, "started", room: View.room(state, room_id).except("players"),
                                    welcome: state.world.dig("rooms", room_id, "on_enter", "text"), **facts)
    end

    # A restart starts over in latest_world, if there is a newer one.
    def self.execute(state:, player_id:, command_text:, latest_world: state.world)
      new_state = state.copy
      events = Turn.new(state: new_state, player_id: player_id).play(command_text, latest_world)
      { events: events, state: new_state }
    rescue StandardError => e
      Rails.logger.error("ClassicGame::Engine error: #{e.full_message(highlight: false)}")
      text = "Something went wrong: #{e.message}"
      { events: [Event.build(state, "refused", player_id: player_id, reason: "error", text: text)], state: state }
    end
  end
end
