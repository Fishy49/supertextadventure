# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ContainerHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :open
          handle_open(command[:target])
        when :close
          handle_close(command[:target])
        when :put
          handle_put(command[:target], command[:modifier])
        else
          failure("I don't understand that command.")
        end
      end

      private

        def handle_open(target)
          return failure("Open what?") unless target

          # Find the container
          container_id, container_def = find_item(target)
          return failure("You don't see that here.") unless container_def

          # Check if it's a container
          return failure("You can't open that.") unless container_def["is_container"]

          # Check if it's already open
          return failure("It's already open.") if game.container_open?(container_id)

          # Check if it's locked
          if container_def["locked"]
            unlock_item = container_def["unlock_item"]
            unlock_flag = container_def["unlock_flag"]
            unlocked_by_flag = unlock_flag && game.get_flag(unlock_flag)
            unlocked_by_item = unlock_item && item?(unlock_item)

            if unlocked_by_flag || unlocked_by_item
              # Unlocked via flag or key - open the container
              game.open_container(container_id)
              message = container_def["on_open_message"] || "You unlock and open the #{container_def['name']}."

              # Show contents if any
              contents = game.container_contents(container_id)
              if contents.any?
                content_names = contents.map { |item_id| world_snapshot.dig("items", item_id, "name") || item_id }
                message += "\n\nInside you see: #{content_names.join(', ')}"
              end

              return success(message)
            else
              locked_msg = container_def["locked_message"] || "It's locked."
              return failure(locked_msg)
            end
          end

          # Open the container
          game.open_container(container_id)
          message = container_def["on_open_message"] || "You open the #{container_def['name']}."

          # Show contents if any
          contents = game.container_contents(container_id)
          if contents.any?
            content_names = contents.map { |item_id| world_snapshot.dig("items", item_id, "name") || item_id }
            message += "\n\nInside you see: #{content_names.join(', ')}"
          end

          success(message)
        end

        def handle_put(target, container_name)
          return failure("Put what in what?") if target.blank? || container_name.blank?

          item_id, item_def = find_carried_item(target)
          return failure("You don't have that.") unless item_def

          container_id, container_def = find_item(container_name)
          return failure("You don't see that here.") unless container_def

          # Not into itself either, nor into something it contains
          if !container_def["is_container"] || with_open_contents([item_id]).include?(container_id)
            return failure("You can't put anything in that.")
          end
          return failure("It's closed.") unless game.container_open?(container_id)

          use_up(item_id)
          game.add_to_container(container_id, item_id)
          success("You put the #{item_def['name']} in the #{container_def['name']}.")
        end

        def handle_close(target)
          return failure("Close what?") unless target

          # Find the container
          container_id, container_def = find_item(target)
          return failure("You don't see that here.") unless container_def

          # Check if it's a container
          return failure("You can't close that.") unless container_def["is_container"]

          # Check if it's already closed
          return failure("It's already closed.") unless game.container_open?(container_id)

          # Close the container
          game.close_container(container_id)
          message = container_def["on_close_message"] || "You close the #{container_def['name']}."

          success(message)
        end
    end
  end
end
