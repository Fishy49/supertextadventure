# frozen_string_literal: true

module ClassicGame
  # Moves the characters and creatures that patrol, or that wait for a flag.
  class NpcMovementProcessor
    class << self
      # One turn passes. Gives who left and who arrived.
      def process(state:, player_id:)
        state.increment_turn_count
        player_room = state.player_state(player_id)["current_room"]

        %w[npcs creatures].flat_map do |kind|
          (state.world[kind] || {}).flat_map do |id, entity|
            next [] if entity["movement"].nil? || state.fought?(id)

            destination = destination_of(state, id, entity["movement"], player_room)
            destination ? move(state, kind, id, destination) : []
          end
        end
      end

      # Who is in a room when the game begins: those placed there, and patrols
      # that are placed nowhere and have their first stop there.
      def starting_in(world, room_id, kind)
        patrols = (world[kind] || {}).select do |id, entity|
          entity.dig("movement", "schedule", 0, "room") == room_id.to_s && !placed?(world, id, kind)
        end
        (world.dig("rooms", room_id.to_s, kind) || []) + patrols.keys
      end

      # Gives who left and who arrived: nothing if there is nobody to move
      def move(state, kind, id, destination)
        from = state.world["rooms"].keys.find { |room_id| state.room_state(room_id)[kind].include?(id) }
        movement = state.world.dig(kind, id, "movement") || {}
        return [] if from == destination
        # In no room: it was killed, unless it was still waiting to arrive
        return [] if from.nil? && (movement["type"] == "patrol" || placed?(state.world, id, kind))

        state.room_state(from)[kind].delete(id) if from
        state.room_state(destination)[kind] << id

        npc = state.thing(kind, id)
        [(Event.build(state, "npc_left", room_id: from, npc: npc, text: movement["depart_msg"]) if from),
         Event.build(state, "npc_arrived", room_id: destination, npc: npc, text: movement["arrive_msg"])].compact
      end

      private

        def placed?(world, id, kind)
          world["rooms"].each_value.any? { |room| room[kind]&.include?(id) }
        end

        # The room to be in from now on, or nil to stay
        def destination_of(state, id, movement, player_room)
          progress = state.npc_movement_state(id)
          return next_stop(progress, movement["schedule"], player_room) if movement["type"] == "patrol"
          return if progress["triggered"] || !state.get_flag(movement["trigger_flag"])

          progress["triggered"] = true
          movement["destination"]
        end

        def next_stop(progress, schedule, player_room)
          index = progress["schedule_index"] ||= 0
          progress["turns_in_step"] = (progress["turns_in_step"] || 0) + 1
          return if progress["turns_in_step"] <= (schedule[index]["duration"] || 1)

          index = (index + 1) % schedule.length
          return if schedule[index]["blocked_while_player_in"]&.include?(player_room)

          progress["schedule_index"] = index
          progress["turns_in_step"] = 1
          schedule[index]["room"]
        end
    end
  end
end
