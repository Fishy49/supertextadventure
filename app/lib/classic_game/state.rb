# frozen_string_literal: true

module ClassicGame
  # A whole game as plain data: the world it was started from, who is where
  # with what, and the seed its dice come from. The same state and the same
  # command always give the same result. Saving it is up to the caller.
  class State
    PARTS = %w[player_states room_states global_flags container_states
               unlocked_exits revealed_exits npc_movement creature_health].freeze

    attr_reader :data

    def self.start(world, seed:, starting_hp: 10)
      new("world_snapshot" => world, "seed" => seed, "starting_hp" => starting_hp, "turn_count" => 0)
    end

    def initialize(data)
      @data = data
      PARTS.each { |part| data[part] ||= {} }
    end

    # Play never changes the world, so a copy shares it
    def copy
      self.class.new(data.except("world_snapshot").deep_dup.merge("world_snapshot" => world))
    end

    # Everyone starts again, in the world as it is now. The dice roll on.
    def restart(latest_world)
      names = data["player_states"].transform_values { |player| player["name"] }
      @data = State.start(latest_world, **data.slice("seed", "starting_hp").symbolize_keys).data
      seat(names)
    end

    # Puts everyone who plays in the game, by id and name
    def seat(names)
      names.each { |id, name| player_state(id)["name"] = name }
    end

    def world
      data["world_snapshot"]
    end

    def starting_room
      world.dig("meta", "starting_room") || world["rooms"]&.keys&.first
    end

    def thing(kind, id)
      { "id" => id, "name" => world.dig(kind, id, "name") || id }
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

    def name_of(player_id)
      data.dig("player_states", player_id.to_s, "name")
    end

    def players_in(room_id)
      data["player_states"].keys.select { |id| player_state(id)["current_room"] == room_id }
    end

    # What the player is in the middle of. It decides what they may type.
    def status(player_id)
      player = player_state(player_id)
      return "confirming" if player["confirming_restart"]
      return "dead" if dead?(player_id)
      return "rolling" if player["pending_roll"]

      player["fighting"] ? "fighting" : "free"
    end

    def dead?(player_id)
      player_state(player_id)["health"].zero?
    end

    # Gives how much it helped
    def heal(player_id, amount)
      player = player_state(player_id)
      before = player["health"]
      player["health"] = [before + amount, player["max_health"]].min
      player["health"] - before
    end

    # Gives the health that is left. The dead fight no more.
    def hurt(player_id, amount)
      player = player_state(player_id)
      player["health"] = [player["health"] - amount, 0].max
      player.delete("fighting") if dead?(player_id)
      player["health"]
    end

    # One creature has one health, whoever fights it
    def creature_health(creature_id)
      data["creature_health"][creature_id] ||= world.dig("creatures", creature_id, "health")
    end

    def health_percent(creature_id)
      (creature_health(creature_id) * 100.0 / world.dig("creatures", creature_id, "health")).round
    end

    def wound(creature_id, amount)
      data["creature_health"][creature_id] = [creature_health(creature_id) - amount, 0].max
    end

    def fought?(creature_id)
      data["player_states"].each_value.any? { |player| player["fighting"] == creature_id }
    end

    # True once in a game: the first time the goal is reached
    def win
      return false if data["won"] || !goal_reached?

      data["won"] = true
    end

    # By a flag that is set, or by a living player who is in the room or has the item
    def goal_reached?
      goal = world["goal"]
      return false unless goal

      living = data["player_states"].values.select { |player| player["health"].positive? }
      get_flag(goal["flag"]) || living.any? do |player|
        player["current_room"] == goal["room"] || player["inventory"].include?(goal["item"])
      end
    end

    def room_state(room_id)
      data["room_states"][room_id.to_s] ||= {
        "items" => [*world.dig("rooms", room_id, "items")],
        "npcs" => NpcMovementProcessor.starting_in(world, room_id, "npcs"),
        "creatures" => NpcMovementProcessor.starting_in(world, room_id, "creatures")
      }
    end

    def get_flag(flag_name)
      data["global_flags"][flag_name.to_s]
    end

    def set_flag(flag_name, value)
      data["global_flags"][flag_name.to_s] = value
    end

    # A plain exit is only a room id; here every exit looks the same
    def exits(room_id)
      (world.dig("rooms", room_id, "exits") || {}).transform_values do |exit|
        exit.is_a?(Hash) ? exit : { "to" => exit }
      end
    end

    def exit_visible?(room_id, direction)
      !exits(room_id).dig(direction, "hidden") || exit_revealed?(room_id, direction)
    end

    # Something pointed the exit out, or the flag it was waiting for is set
    def exit_revealed?(room_id, direction)
      exit = exits(room_id)[direction]
      data["revealed_exits"].key?("#{room_id}_#{direction}") || (exit["hidden"] && get_flag(exit["requires_flag"]))
    end

    def reveal_exit(room_id, direction)
      data["revealed_exits"]["#{room_id}_#{direction}"] = true
    end

    def exit_unlocked?(room_id, direction)
      data["unlocked_exits"].key?("#{room_id}_#{direction}")
    end

    def unlock_exit(room_id, direction, once: false)
      data["unlocked_exits"]["#{room_id}_#{direction}"] = once ? "once" : true
    end

    # An exit unlocked for one passage locks again behind the player
    def relock_exit(room_id, direction)
      data["unlocked_exits"].delete_if { |key, value| key == "#{room_id}_#{direction}" && value == "once" }
    end

    # Containers start closed unless the world says starts_closed: false
    def container_open?(item_id)
      item = world.dig("items", item_id) || {}
      item["is_container"] == true && container_state(item_id).fetch("open") { item["starts_closed"] == false }
    end

    def open_container(container_id)
      container_state(container_id)["open"] = true
    end

    def close_container(container_id)
      container_state(container_id)["open"] = false
    end

    def contents(container_id)
      container_state(container_id)["contents"] ||= [*world.dig("items", container_id, "contents")]
    end

    # What can be taken out of an item, however deep: nothing unless it is an open container
    def contents_in_reach(item_id, around = [])
      return [] if around.include?(item_id) || !container_open?(item_id)

      contents(item_id).flat_map { |id| [id, *contents_in_reach(id, [*around, item_id])] }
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
