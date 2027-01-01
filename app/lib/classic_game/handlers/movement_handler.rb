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
          new_room_def = world.dig("rooms", room_id)
          return failure("Error: Room '#{room_id}' not found.") unless new_room_def

          first_visit = !player_state["visited_rooms"]&.include?(room_id)

          # Update player state
          new_state = player_state.dup
          new_state["current_room"] = room_id
          new_state["visited_rooms"] ||= []
          new_state["visited_rooms"] << room_id unless new_state["visited_rooms"].include?(room_id)

          new_state["room_entries"] ||= {}
          new_state["room_entries"][room_id] = (new_state["room_entries"][room_id] || 0) + 1

          update_player_state(new_state)

          # Generate room description
          description = generate_room_description(room_id, new_room_def, first_visit)

          success(description)
        end

        def generate_room_description(room_id, room_def, first_visit)
          lines = []

          # Room name
          lines << "=== #{room_def['name']} ==="
          lines << ""

          # Room description
          lines << room_def["description"]

          # Show on_enter message if first visit and exists
          if first_visit && room_def["on_enter"]
            on_enter = room_def["on_enter"]
            if on_enter.is_a?(Hash) && on_enter["type"] == "message"
              lines << ""
              lines << on_enter["text"]
            end
          end

          # List visible items
          room_state = state.room_state(room_id)
          visible_items = room_state["items"] || []
          if visible_items.any?
            lines << ""
            item_names = visible_items.map { |item_id| world.dig("items", item_id, "name") || item_id }
            lines << "You see: #{item_names.join(', ')}"
          end

          # List NPCs
          npcs = room_state["npcs"] || []
          if npcs.any?
            lines << ""
            npc_names = npcs.map { |npc_id| world.dig("npcs", npc_id, "name") || npc_id }
            lines << "Present: #{npc_names.join(', ')}"
          end

          # List creatures
          creatures = room_state["creatures"] || []
          if creatures.any?
            lines << ""
            creature_names = creatures.map do |creature_id|
              world.dig("creatures", creature_id, "name") || creature_id
            end
            lines << "Creatures: #{creature_names.join(', ')}"
          end

          # List exits (filter out hidden unrevealed exits)
          exits = room_def["exits"] || {}
          visible_exits = exits.select do |direction, exit_data|
            if exit_data.is_a?(Hash) && exit_data["hidden"]
              # Check if revealed
              state.exit_revealed?(room_id, direction.to_s)
            else
              true
            end
          end

          if visible_exits.any?
            lines << ""

            # Check if any exits have descriptive messages to show
            exit_descriptions = []
            visible_exits.each do |direction, exit_data|
              next unless exit_data.is_a?(Hash)

              # Show reveal_msg for revealed hidden exits
              if exit_data["hidden"] && exit_data["reveal_msg"].present? && state.exit_revealed?(room_id,
                                                                                                 direction.to_s)
                exit_descriptions << exit_data["reveal_msg"]
              end

              # Show unlocked_msg for unlocked exits
              if exit_data["unlocked_msg"].present? && state.exit_unlocked?(room_id, direction.to_s)
                exit_descriptions << exit_data["unlocked_msg"]
              end
            end

            # Show exit descriptions if any
            if exit_descriptions.any?
              exit_descriptions.each { |desc| lines << desc }
              lines << ""
            end

            lines << "Exits: #{visible_exits.keys.map { |k| k.to_s.upcase }.join(', ')}"
          end

          lines.join("\n")
        end
    end
  end
end
