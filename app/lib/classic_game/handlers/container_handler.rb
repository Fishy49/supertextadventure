# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ContainerHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :open then handle_open(command[:target])
        when :close then handle_close(command[:target])
        when :put then handle_put(command[:target], command[:modifier])
        end
      end

      private

        def handle_open(target)
          return failure("Open what?") if target.blank?

          id, container = find_item(target)
          return failure("You don't see that here.") unless container
          return failure("You can't open that.") unless container["is_container"]
          return failure("It's already open.") if state.container_open?(id)
          return failure(container["locked_message"] || "It's locked.") if locked?(container)

          state.open_container(id)
          opened = container["on_open_message"] ||
                   "You #{'unlock and ' if container['locked']}open the #{container['name']}."
          success([opened, inside(id)].compact.join("\n\n"))
        end

        def locked?(container)
          return false unless container["locked"]

          flag = container["unlock_flag"]
          !(flag && state.get_flag(flag)) && !item?(container["unlock_item"])
        end

        def handle_put(target, container_name)
          return failure("Put what in what?") if target.blank? || container_name.blank?

          item_id, item = find_carried_item(target)
          return failure("You don't have that.") unless item

          id, container = find_item(container_name)
          return failure("You don't see that here.") unless container

          # Not into itself either, nor into something it contains
          if !container["is_container"] || with_contents([item_id]).include?(id)
            return failure("You can't put anything in that.")
          end
          return failure("It's closed.") unless state.container_open?(id)

          take_one(item_id, [player["inventory"]])
          state.contents(id) << item_id
          success("You put the #{item['name']} in the #{container['name']}.")
        end

        def handle_close(target)
          return failure("Close what?") if target.blank?

          id, container = find_item(target)
          return failure("You don't see that here.") unless container
          return failure("You can't close that.") unless container["is_container"]
          return failure("It's already closed.") unless state.container_open?(id)

          state.close_container(id)
          success(container["on_close_message"] || "You close the #{container['name']}.")
        end
    end
  end
end
