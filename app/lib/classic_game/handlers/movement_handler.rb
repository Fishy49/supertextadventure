# frozen_string_literal: true

module ClassicGame
  module Handlers
    class MovementHandler < BaseHandler
      def handle(command)
        return failure("Go where?") if command[:target].blank?

        direction = find_exit(command[:target])
        return failure("You can't go that way.") unless direction && state.exit_visible?(room_id, direction)

        exit = exits[direction]
        return failure(exit["locked_msg"] || "That way is blocked.") if locked?(direction, exit)

        state.relock_exit(room_id, direction)
        move_to(exit["to"])
      end

      private

        # An unlocked exit lets the player pass, whatever else locks it
        def locked?(direction, exit)
          return false if state.exit_unlocked?(room_id, direction)

          exit["use_item"].present? ||
            (exit["requires_flag"] && !state.get_flag(exit["requires_flag"])) ||
            (exit["requires"] && !item?(exit["requires"]))
        end

        def move_to(destination)
          first_visit = player["visited_rooms"].exclude?(destination)
          player["current_room"] = destination
          player["visited_rooms"] |= [destination]
          entries = (player["room_entries"] ||= {})
          entries[destination] = (entries[destination] || 0) + 1

          success(RoomText.describe(state, destination, welcome: first_visit))
        end
    end
  end
end
