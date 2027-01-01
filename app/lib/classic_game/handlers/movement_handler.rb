# frozen_string_literal: true

module ClassicGame
  module Handlers
    class MovementHandler < BaseHandler
      def handle(command)
        return failure("Go where?") if command[:target].blank?

        # Get exit from current room
        direction = find_exit_by_keyword_or_direction(command[:target])
        exit_data = direction && current_room_def.dig("exits", direction)
        return failure("You can't go that way.") unless exit_data

        # Handle simple string exit vs. complex exit object
        if exit_data.is_a?(String)
          move_to_room(exit_data)
        elsif exit_data.is_a?(Hash)
          handle_complex_exit(exit_data, direction)
        else
          failure("Something is wrong with that exit.")
        end
      end

      private

        def handle_complex_exit(exit_data, direction)
          destination = exit_data["to"]
          requires = exit_data["requires"]
          requires_flag = exit_data["requires_flag"]
          locked_msg = exit_data["locked_msg"] || "That way is blocked."
          hidden = exit_data["hidden"]

          # Check if exit is hidden and not yet revealed
          if hidden && !state.exit_revealed?(player_state["current_room"], direction)
            # Check if it should be auto-revealed by flag
            return failure("You can't go that way.") unless requires_flag && state.get_flag(requires_flag)

            state.reveal_exit(player_state["current_room"], direction)
          end

          # An unlocked exit lets the player pass, whatever else locks it
          if state.exit_unlocked?(player_state["current_room"], direction)
            state.relock_exit(player_state["current_room"], direction)
            return move_to_room(destination)
          end

          return failure(locked_msg) if exit_data["use_item"].present?

          # Check flag requirement
          return failure(locked_msg) if requires_flag && !state.get_flag(requires_flag)

          # Check inventory requirement
          return failure(locked_msg) if requires && !item?(requires)

          # All checks passed, can move
          move_to_room(destination)
        end

        def move_to_room(room_id)
          first_visit = !player_state["visited_rooms"]&.include?(room_id)

          # Update player state
          new_state = player_state.dup
          new_state["current_room"] = room_id
          new_state["visited_rooms"] ||= []
          new_state["visited_rooms"] << room_id unless new_state["visited_rooms"].include?(room_id)

          new_state["room_entries"] ||= {}
          new_state["room_entries"][room_id] = (new_state["room_entries"][room_id] || 0) + 1

          update_player_state(new_state)

          success(RoomText.describe(state, room_id, welcome: first_visit))
        end
    end
  end
end
