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
          return refuse(:open_what) if target.blank?

          id, container = find_item(target)
          return refuse(:not_here) unless container
          return refuse(:cannot_open) unless container["is_container"]
          return refuse(:already_open) if state.container_open?(id)
          return refuse(:locked, text: container["locked_message"]) if locked?(container)

          state.open_container(id)
          [event("opened", container: item(id), unlocked: container["locked"], text: container["on_open_message"],
                           contents: state.contents(id).map { |inside| item(inside) })]
        end

        def locked?(container)
          return false unless container["locked"]

          flag = container["unlock_flag"]
          !(flag && state.get_flag(flag)) && !item?(container["unlock_item"])
        end

        def handle_put(target, container_name)
          return refuse(:put_what) if target.blank? || container_name.blank?

          item_id, = find_carried_item(target)
          return refuse(:not_carried) unless item_id

          id, container = find_item(container_name)
          return refuse(:not_here) unless container

          # Not into itself either, nor into something it contains
          return refuse(:cannot_hold) if !container["is_container"] || with_contents([item_id]).include?(id)
          return refuse(:closed) unless state.container_open?(id)

          take_one(item_id, [player["inventory"]])
          state.contents(id) << item_id
          [event("put", item: item(item_id), container: item(id))]
        end

        def handle_close(target)
          return refuse(:close_what) if target.blank?

          id, container = find_item(target)
          return refuse(:not_here) unless container
          return refuse(:cannot_close) unless container["is_container"]
          return refuse(:already_closed) unless state.container_open?(id)

          state.close_container(id)
          [event("closed", container: item(id), text: container["on_close_message"])]
        end
    end
  end
end
