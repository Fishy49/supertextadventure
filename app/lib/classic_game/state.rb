# frozen_string_literal: true

module ClassicGame
  # A whole game as plain data: the world it was started from, who is where
  # with what, and the seed its dice come from. The same state and the same
  # command always give the same result. Saving it is up to the caller.
  class State
    PARTS = %w[player_states room_states global_flags container_states
               unlocked_exits revealed_exits npc_movement].freeze

    attr_reader :data

    def self.start(world, seed:, starting_hp: 10)
      new("world_snapshot" => world, "seed" => seed, "starting_hp" => starting_hp, "turn_count" => 0)
    end

    # The same item can be there twice, so take out one and leave the rest
    def self.without_one(item_ids, item_id)
      index = item_ids.index(item_id)
      index ? item_ids[0...index] + item_ids[(index + 1)..] : item_ids
    end

    def initialize(data)
      @data = data
      PARTS.each { |part| data[part] ||= {} }
    end

    # Play never changes the world, so a copy shares it
    def copy
      State.new(data.except("world_snapshot").deep_dup.merge("world_snapshot" => world))
    end

    # Everyone starts again, in the world as it is now. The dice roll on.
    def restart(latest_world)
      @data = State.start(latest_world, **data.slice("seed", "starting_hp").symbolize_keys).data
    end

    def world
      data["world_snapshot"]
    end

    def starting_room
      world.dig("meta", "starting_room") || world["rooms"]&.keys&.first
    end

    def names(kind, ids)
      ids.map { |id| world.dig(kind, id, "name") || id }
    end

    # Every roll in the game. It also moves the seed on.
    def rand(range)
      random = Random.new(data["seed"])
      data["seed"] = random.rand(2**53)
      random.rand(range)
    end

    def player_state(player_id)
      data["player_states"][player_id.to_s] ||= {
        "current_room" => starting_room,
        "inventory" => [],
        "health" => data["starting_hp"],
        "max_health" => data["starting_hp"],
        "visited_rooms" => [starting_room]
      }
    end

    def update_player_state(player_id, new_state)
      data["player_states"][player_id.to_s] = new_state
    end

    def room_state(room_id)
      data["room_states"][room_id.to_s] ||= {
        "items" => [*world.dig("rooms", room_id, "items")],
        "npcs" => NpcMovementProcessor.starting_in(world, room_id, "npcs"),
        "creatures" => NpcMovementProcessor.starting_in(world, room_id, "creatures")
      }
    end

    def update_room_state(room_id, new_state)
      data["room_states"][room_id.to_s] = new_state
    end

    def get_flag(flag_name)
      data["global_flags"][flag_name.to_s]
    end

    def set_flag(flag_name, value)
      data["global_flags"][flag_name.to_s] = value
    end

    def exit_unlocked?(room_id, direction)
      data["unlocked_exits"]["#{room_id}_#{direction}"] || false
    end

    def unlock_exit(room_id, direction, once: false)
      data["unlocked_exits"]["#{room_id}_#{direction}"] = once ? "once" : true
    end

    # An exit unlocked for one passage locks again behind the player
    def relock_exit(room_id, direction)
      data["unlocked_exits"].delete_if { |key, value| key == "#{room_id}_#{direction}" && value == "once" }
    end

    def exit_revealed?(room_id, direction)
      data["revealed_exits"]["#{room_id}_#{direction}"] || false
    end

    def reveal_exit(room_id, direction)
      data["revealed_exits"]["#{room_id}_#{direction}"] = true
    end

    # Containers start closed unless the world says starts_closed: false
    def container_open?(container_id)
      container_state(container_id).fetch("open") { world.dig("items", container_id, "starts_closed") == false }
    end

    def open_container(container_id)
      container_state(container_id)["open"] = true
    end

    def close_container(container_id)
      container_state(container_id)["open"] = false
    end

    def container_contents(container_id)
      container_state(container_id)["contents"] || world.dig("items", container_id, "contents") || []
    end

    def add_to_container(container_id, item_id)
      container_state(container_id)["contents"] = container_contents(container_id) + [item_id]
    end

    def remove_from_container(container_id, item_id)
      container_state(container_id)["contents"] = State.without_one(container_contents(container_id), item_id)
    end

    def turn_count
      data["turn_count"]
    end

    def increment_turn_count
      data["turn_count"] += 1
    end

    def npc_movement_state(entity_id)
      data["npc_movement"][entity_id] ||= {}
    end

    private

      def container_state(container_id)
        data["container_states"][container_id] ||= {}
      end
  end
end
