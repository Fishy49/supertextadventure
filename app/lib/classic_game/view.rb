# frozen_string_literal: true

module ClassicGame
  # What a player can see of the game, as plain data. Whoever shows a game
  # reads this and never the state itself.
  class View
    class << self
      # The reader is not listed among the players who are there
      def room(state, room_id, reader: nil)
        here = state.room_state(room_id)
        {
          "id" => room_id,
          **state.world.dig("rooms", room_id).slice("name", "description"),
          "items" => here["items"].map { |id| item(state, id) },
          "npcs" => here["npcs"].map { |id| state.thing("npcs", id) },
          "creatures" => here["creatures"].map { |id| state.thing("creatures", id) },
          "players" => (state.players_in(room_id) - [reader.to_s]).map do |id|
            { "id" => id, "name" => state.name_of(id) }
          end,
          "exits" => exits(state, room_id)
        }
      end

      private

        def item(state, id)
          return state.thing("items", id) unless state.container_open?(id)

          state.thing("items", id).merge("contents" => state.contents(id).map { |inside| item(state, inside) })
        end

        def exits(state, room_id)
          visible = state.exits(room_id).select { |direction, _| state.exit_visible?(room_id, direction) }
          visible.map do |direction, exit|
            notes = [(exit["reveal_msg"] if exit["hidden"]),
                     (exit["unlocked_msg"] if state.exit_unlocked?(room_id, direction))]
            { "direction" => direction, "text" => notes.compact_blank.join("\n").presence }.compact
          end
        end
    end
  end
end
