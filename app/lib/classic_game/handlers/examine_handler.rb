# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ExamineHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :look then command[:target] ? examine(command[:target]) : success(RoomText.describe(state, room_id))
        when :examine then command[:target] ? examine(command[:target]) : refuse(:examine_what)
        when :inventory then [event("inventory")]
        end
      end

      private

        def examine(target)
          if (id, item_def = find_item(target))
            examine_item(id, item_def)
          elsif (id, npc = find_npc(target))
            [event("examined", npc: state.thing("npcs", id), text: npc["description"])]
          elsif (id, creature = find_creature(target))
            [event("examined", creature: state.thing("creatures", id), text: creature["description"],
                               health: (state.health_percent(id) if player["fighting"] == id))]
          elsif (Naming.words(target) - Naming.words(room["description"])).empty?
            [event("examined")]
          else
            refuse(:not_here)
          end
        end

        def examine_item(id, item_def)
          return examine_container(id, item_def) if item_def["is_container"]

          on_examine = item_def["on_examine"] || {}
          direction = on_examine["reveals_exit"]
          exit = reveal_exit(direction) if direction
          return [event("examined", item: item(id), text: item_def["description"])] unless exit

          [event("examined", item: item(id), text: on_examine["text"] || item_def["description"]),
           event("exit_shown", exit: direction, text: exit["reveal_msg"])]
        end

        def examine_container(id, item_def)
          open = state.container_open?(id)
          text = item_def[open ? "open_description" : "closed_description"] || item_def["description"]
          [event("examined", item: item(id), text: text,
                             contents: (contents(id) if open), empty_text: item_def["empty_message"])]
        end
    end
  end
end
