# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ExamineHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :look then command[:target] ? examine(command[:target]) : success(RoomText.describe(state, room_id))
        when :examine then command[:target] ? examine(command[:target]) : failure("Examine what?")
        when :inventory then success("Thine inventory is innith thine sidebar!")
        end
      end

      private

        def examine(target)
          if (id, item = find_item(target))
            success(item_text(id, item))
          elsif (_, npc = find_npc(target))
            success(npc["description"] || "You see #{npc['name']}.")
          elsif (id, creature = find_creature(target))
            success(creature_text(id, creature))
          elsif (Naming.words(target) - Naming.words(room["description"])).empty?
            success("You see nothing special about that.")
          else
            failure("You don't see that here.")
          end
        end

        def item_text(id, item)
          description = item["description"] || "You see nothing special about the #{item['name']}."

          if (direction = item.dig("on_examine", "reveals_exit"))
            exit = reveal_exit(direction)
            return description unless exit

            return [item.dig("on_examine", "text") || description, exit["reveal_msg"]].compact.join("\n\n")
          end

          item["is_container"] ? container_text(id, item) : description
        end

        def container_text(id, item)
          open = state.container_open?(id)
          description = item[open ? "open_description" : "closed_description"] || item["description"] ||
                        "The #{item['name']} is #{open ? 'open' : 'closed'}."
          return description unless open

          "#{description}\n\n#{inside(id) || item['empty_message'] || "It's empty."}"
        end

        def creature_text(id, creature)
          description = creature["description"] || "You see #{creature['name']}."
          combat = player["combat"]
          return description unless combat && combat["creature_id"] == id

          health = (combat["creature_health"].to_f / combat["creature_max_health"] * 100).round
          "#{description}\n\nThe creature appears to be at #{health}% health."
        end
    end
  end
end
