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

    # From outside the game: the host heals a player, or hurts them if change is negative
    def self.change_health(state:, player_id:, change:)
      new_state = state.copy
      player = new_state.player_state(player_id)
      before = player["health"]
      change.positive? ? new_state.heal(player_id, change) : new_state.hurt(player_id, -change)
      return { events: [], state: state } if player["health"] == before

      about = { player_id: player_id, room_id: player["current_room"] }
      events = [Event.build(new_state, "health_changed", **about, previous_health: before,
                                                                  current_health: player["health"])]
      events << Event.build(new_state, "died", **about) if new_state.dead?(player_id)
      { events: events, state: new_state }
    end

    # Told once in a game, in the same answer as what reached the goal
    def self.victory(state, player_id = nil)
      return [] unless state.win

      [Event.build(state, "won", player_id: player_id, text: state.world.dig("goal", "text"))]
    end

    # A restart starts over in latest_world, if there is a newer one.
    def self.execute(state:, player_id:, command_text:, latest_world: state.world)
      new_state = state.copy
      events = Turn.new(state: new_state, player_id: player_id).play(command_text, latest_world)
      { events: events + victory(new_state, player_id), state: new_state }
    rescue StandardError => e
      Rails.logger.error("ClassicGame::Engine error: #{e.full_message(highlight: false)}")
      text = "Something went wrong: #{e.message}"
      { events: [Event.build(state, "refused", player_id: player_id, reason: "error", text: text)], state: state }
    end
  end
end
