# frozen_string_literal: true

module ClassicGame
  # What a player reads about a room: at the start, on arrival and for LOOK.
  module RoomText
    module_function

    def opening(state)
      "#{describe(state, state.starting_room, welcome: true)}\n\nType HELP for available commands."
    end

    def describe(state, room_id, welcome: false)
      room = state.world.dig("rooms", room_id)
      here = state.room_state(room_id)
      exits = visible_exits(state, room_id)

      [
        "=== #{room['name']} ===",
        room["description"],
        (room.dig("on_enter", "text") if welcome),
        listing("You see", state.names("items", here["items"])),
        listing("Present", state.names("npcs", here["npcs"])),
        listing("Creatures", state.names("creatures", here["creatures"])),
        exit_notes(state, room_id, exits),
        listing("Exits", exits.keys.map(&:upcase))
      ].compact_blank.join("\n\n")
    end

    def visible_exits(state, room_id)
      exits = state.world.dig("rooms", room_id, "exits") || {}
      exits.reject { |way, exit| exit.is_a?(Hash) && exit["hidden"] && !state.exit_revealed?(room_id, way) }
    end

    def exit_notes(state, room_id, exits)
      exits.select { |_, exit| exit.is_a?(Hash) }.flat_map do |way, exit|
        [(exit["reveal_msg"] if exit["hidden"]), (exit["unlocked_msg"] if state.exit_unlocked?(room_id, way))]
      end.compact_blank.join("\n")
    end

    def listing(label, names)
      "#{label}: #{names.join(', ')}" if names.any?
    end
  end
end
