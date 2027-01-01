# frozen_string_literal: true

module ClassicGame
  # Which containers are open and what is in them. Shared by the Game model and
  # HeadlessGame, so a saved game and the CLI cannot drift apart.
  module Containers
    # The same item can be there twice, so take out one and leave the rest
    def self.without_one(item_ids, item_id)
      index = item_ids.index(item_id)
      index ? item_ids[0...index] + item_ids[(index + 1)..] : item_ids
    end

    def container_open?(container_id)
      open = container_state(container_id)["open"]
      return open unless open.nil?

      # Containers start closed unless the world says starts_closed: false
      world_snapshot.dig("items", container_id.to_s, "starts_closed") == false
    end

    def open_container(container_id)
      update_container(container_id, "open" => true)
    end

    def close_container(container_id)
      update_container(container_id, "open" => false)
    end

    def container_contents(container_id)
      state = container_state(container_id)
      original = world_snapshot.dig("items", container_id.to_s, "contents") || []
      # Games saved before "contents" existed only list what was taken out
      state["contents"] || (original - (state["removed_items"] || []))
    end

    def add_to_container(container_id, item_id)
      update_container(container_id, "contents" => container_contents(container_id) + [item_id])
    end

    def remove_from_container(container_id, item_id)
      update_container(container_id, "contents" => Containers.without_one(container_contents(container_id), item_id))
    end

    private

      def container_state(container_id)
        game_state.dig("container_states", container_id.to_s) || {}
      end

      def update_container(container_id, changes)
        game_state["container_states"] ||= {}
        game_state["container_states"][container_id.to_s] = container_state(container_id).merge(changes)
        save!
      end
  end
end
