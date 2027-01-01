# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ExamineHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :look
          handle_look(command[:target])
        when :examine
          handle_examine(command[:target])
        when :inventory
          handle_inventory
        else
          failure("I don't understand that command.")
        end
      end

      private

        def handle_look(target)
          if target.blank?
            success(RoomText.describe(state, player_state["current_room"]))
          else
            # Look at specific thing
            handle_examine(target)
          end
        end

        def handle_examine(target)
          return failure("Examine what?") unless target

          # Try to find in room items or open containers
          item_id, item_def = find_item(target)
          if item_def
            # Check if examining reveals an exit
            if item_def["on_examine"]&.dig("reveals_exit")
              description = item_def["description"] || "You see nothing special about the #{item_def['name']}."
              return handle_examine_reveals_exit(item_def, description)
            end

            # Check if it's a container
            return handle_examine_container(item_id, item_def) if item_def["is_container"]

            # Regular item examination
            description = item_def["description"] || "You see nothing special about the #{item_def['name']}."
            return success(description)
          end

          # Try to find NPC
          _npc_id, npc_def = find_npc(target)
          return success(npc_def["description"] || "You see #{npc_def['name']}.") if npc_def

          # Try to find creature
          creature_id, creature_def = find_creature(target)
          if creature_def
            description = creature_def["description"] || "You see #{creature_def['name']}."

            # Show health if in combat with this creature
            if in_combat_with?(creature_id)
              combat = player_state["combat"]
              health_pct = (combat["creature_health"].to_f / combat["creature_max_health"] * 100).round
              description += "\n\nThe creature appears to be at #{health_pct}% health."
            end

            return success(description)
          end

          # Check if it's a room feature mentioned in description
          if (Naming.words(target) - Naming.words(current_room_def["description"])).empty?
            return success("You see nothing special about that.")
          end

          failure("You don't see that here.")
        end

        def handle_examine_reveals_exit(item_def, base_description)
          on_examine = item_def["on_examine"]
          direction = on_examine["reveals_exit"]
          reveal_text = on_examine["text"] || base_description

          # Check if exit exists in current room
          exit_data = current_room_def.dig("exits", direction.to_s) || current_room_def.dig("exits", direction.to_sym)

          # If exit doesn't exist, just show the description
          return success(base_description) unless exit_data

          # Check if already revealed
          return success(base_description) if state.exit_revealed?(player_state["current_room"], direction)

          # Reveal the exit
          state.reveal_exit(player_state["current_room"], direction)

          # Build response with reveal message
          lines = [reveal_text]

          if exit_data.is_a?(Hash) && exit_data["reveal_msg"]
            lines << ""
            lines << exit_data["reveal_msg"]
          end

          success(lines.join("\n"))
        end

        def handle_examine_container(container_id, container_def)
          is_open = state.container_open?(container_id)

          # Get appropriate description based on state
          state_key = is_open ? "open_description" : "closed_description"
          state_label = is_open ? "open" : "closed"
          description = container_def[state_key] ||
                        container_def["description"] ||
                        "The #{container_def['name']} is #{state_label}."

          # If open, list contents
          if is_open
            contents = state.container_contents(container_id)
            if contents.any?
              content_names = contents.map { |item_id| world.dig("items", item_id, "name") || item_id }
              description += "\n\nInside you see: #{content_names.join(', ')}"
            elsif container_def["empty_message"]
              description += "\n\n#{container_def['empty_message']}"
            else
              description += "\n\nIt's empty."
            end
          end

          success(description)
        end

        def handle_inventory
          success("Thine inventory is innith thine sidebar!")
        end
    end
  end
end
