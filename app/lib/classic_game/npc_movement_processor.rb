# frozen_string_literal: true

module ClassicGame
  class NpcMovementProcessor
    # Direction words for the default depart and arrive lines. Compass points
    # read as themselves ("heads east", "arrives from the east").
    DEPART_WORDS = { "in" => "inside", "out" => "outside" }.freeze
    ARRIVE_WORDS = {
      "up" => "from above",
      "down" => "from below",
      "in" => "from inside",
      "out" => "from outside"
    }.freeze

    class << self
      def process(game:, user_id:)
        game.increment_turn_count

        player_state = game.player_state(user_id)
        player_room = player_state["current_room"]
        combat_creature_id = player_state.dig("combat", "creature_id")

        world = game.world_snapshot
        messages = []

        collect_movable_entities(world).each do |entity|
          entity_id, entity_def, = entity
          next if entity_id == combat_creature_id

          movement = entity_def["movement"]
          entity_messages = case movement["type"]
                            when "patrol"
                              process_patrol(game, entity, player_room, world)
                            when "triggered"
                              process_triggered(game, entity, player_room, world)
                            else
                              []
                            end

          messages.concat(entity_messages)
        end

        messages
      end

      private

        def collect_movable_entities(world)
          entities = []
          %w[npcs creatures].each do |entity_type|
            (world[entity_type] || {}).each do |entity_id, entity_def|
              next unless entity_def.is_a?(Hash) && entity_def["movement"]

              entities << [entity_id, entity_def, entity_type]
            end
          end
          entities
        end

        def process_patrol(game, entity, player_room, world)
          entity_id, entity_def, entity_type = entity
          state = game.npc_movement_state(entity_id)
          state = { "schedule_index" => 0, "turns_in_step" => 0 } if state.empty?

          state["turns_in_step"] += 1

          schedule = entity_def.dig("movement", "schedule")
          current_step = schedule[state["schedule_index"]]

          messages = []

          if state["turns_in_step"] > current_step["duration"]
            next_index = (state["schedule_index"] + 1) % schedule.length
            next_step = schedule[next_index]

            blocked = next_step["blocked_while_player_in"]
            if blocked.is_a?(Array) && blocked.include?(player_room)
              game.update_npc_movement_state(entity_id, state)
              return []
            end

            state["schedule_index"] = next_index
            state["turns_in_step"] = 1

            current_room = find_entity_room(game, entity_id, entity_type, world)
            target_room = next_step["room"]

            if current_room && current_room != target_room
              move_entity(game, entity_id, entity_type, current_room, target_room)
              messages = build_messages(game, entity_def, current_room, target_room, player_room)
            end
          end

          game.update_npc_movement_state(entity_id, state)
          messages
        end

        def process_triggered(game, entity, player_room, world)
          entity_id, entity_def, entity_type = entity
          movement = entity_def["movement"]
          state = game.npc_movement_state(entity_id)

          return [] if state["triggered"]
          return [] unless game.get_flag(movement["trigger_flag"])

          current_room = find_entity_room(game, entity_id, entity_type, world)

          state["triggered"] = true
          game.update_npc_movement_state(entity_id, state)

          destination = movement["destination"]
          return [] unless current_room && current_room != destination

          move_entity(game, entity_id, entity_type, current_room, destination)
          build_messages(game, entity_def, current_room, destination, player_room)
        end

        def move_entity(game, entity_id, entity_type, from_room, to_room)
          old_state = game.room_state(from_room).dup
          old_state[entity_type] = (old_state[entity_type] || []).dup
          old_state[entity_type].delete(entity_id)
          game.update_room_state(from_room, old_state)

          new_state = game.room_state(to_room).dup
          new_state[entity_type] = (new_state[entity_type] || []).dup
          new_state[entity_type] << entity_id unless new_state[entity_type].include?(entity_id)
          game.update_room_state(to_room, new_state)
        end

        def find_entity_room(game, entity_id, entity_type, world)
          (world["rooms"] || {}).each_key do |room_id|
            return room_id if game.room_state(room_id)[entity_type]&.include?(entity_id)
          end
          nil
        end

        def build_messages(game, entity_def, from_room, to_room, player_room)
          messages = []
          movement = entity_def["movement"]
          name = entity_def["name"]

          if from_room == player_room
            messages << (movement["depart_msg"] || default_depart(game, name, from_room, to_room))
          end
          if to_room == player_room
            messages << (movement["arrive_msg"] || default_arrive(game, name, to_room, from_room))
          end

          messages
        end

        # Without authored text, say what someone standing in the room would
        # see: which way the entity went ("The Guard heads east.") or came in
        # from ("The Guard arrives from the west."). When no visible exit
        # connects the two rooms, fall back to the direction-free line.
        def default_depart(game, name, room_id, destination)
          direction = visible_exit_toward(game, room_id, destination)
          return "The #{name} leaves." unless direction

          "The #{name} heads #{DEPART_WORDS.fetch(direction, direction)}."
        end

        def default_arrive(game, name, room_id, origin)
          direction = visible_exit_toward(game, room_id, origin)
          return "The #{name} arrives." unless direction

          "The #{name} arrives #{ARRIVE_WORDS.fetch(direction) { "from the #{direction}" }}."
        end

        # The direction of the first exit out of room_id that leads to
        # target_room, skipping hidden exits the player has not found yet so
        # the narration never gives one away.
        def visible_exit_toward(game, room_id, target_room)
          exits = game.world_snapshot.dig("rooms", room_id, "exits") || {}
          exits.each do |direction, exit_data|
            direction = direction.to_s
            target = exit_data.is_a?(Hash) ? exit_data["to"] : exit_data
            next unless target == target_room
            next if exit_data.is_a?(Hash) && exit_data["hidden"] && !game.exit_revealed?(room_id, direction)

            return direction
          end
          nil
        end
    end
  end
end
