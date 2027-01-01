# frozen_string_literal: true

module ClassicGame
  # What the handlers share: who is playing, where they are, what is in reach.
  class BaseHandler
    attr_reader :state, :player_id

    delegate :world, to: :state

    def initialize(state:, player_id:)
      @state = state
      @player_id = player_id
    end

    private

      def player
        state.player_state(player_id)
      end

      def room_id
        player["current_room"]
      end

      # The room as the world describes it
      def room
        world.dig("rooms", room_id)
      end

      # What is in the room now: items, npcs and creatures
      def here
        state.room_state(room_id)
      end

      def exits
        state.exits(room_id)
      end

      def find_exit(typed)
        direction = Naming.find(exits, typed) || CommandParser.direction(typed).to_s
        direction if exits.key?(direction)
      end

      # Gives the exit if there is one and nobody knew of it yet
      def reveal_exit(direction)
        return if exits[direction].nil? || state.exit_revealed?(room_id, direction)

        state.reveal_exit(room_id, direction)
        exits[direction]
      end

      # All of these give the id and the definition, or nil
      def find_item(typed, among: items_in_reach)
        find_thing("items", among, typed)
      end

      def find_carried_item(typed)
        find_thing("items", player["inventory"], typed)
      end

      def find_npc(typed)
        find_thing("npcs", here["npcs"], typed)
      end

      def find_creature(typed)
        find_thing("creatures", here["creatures"], typed)
      end

      def find_thing(kind, ids, typed)
        things = (world[kind] || {}).slice(*ids)
        id = Naming.find(things, typed)
        [id, things[id]] if id
      end

      def items_in_reach
        with_contents(here["items"] + player["inventory"])
      end

      # These items and everything in the open containers among them
      def with_contents(item_ids)
        item_ids + item_ids.flat_map { |id| state.contents_in_reach(id) }
      end

      # The lists an item in the room can be on: the floor, then open containers
      def places
        [here["items"], *items_in_reach.select { |id| state.container_open?(id) }.map { |id| state.contents(id) }]
      end

      # The same item can be there twice, so take one and leave the rest
      def take_one(item_id, lists)
        list = lists.find { |ids| ids.include?(item_id) }
        list&.delete_at(list.index(item_id))
      end

      def use_up(item_id)
        take_one(item_id, [player["inventory"], *places])
      end

      def item?(item_id)
        player["inventory"].include?(item_id)
      end

      def inside(container_id)
        names = state.names("items", state.contents(container_id))
        "Inside you see: #{names.join(', ')}" if names.any?
      end

      def in_combat?
        player.dig("combat", "active") == true
      end

      # Only combat and attacking still work on copies
      def player_state
        player
      end

      def update_player_state(new_state)
        state.update_player_state(player_id, new_state)
      end

      def update_room_state(room_id, new_state)
        state.update_room_state(room_id, new_state)
      end

      # Get total weapon damage from inventory
      def get_weapon_damage(inventory)
        max_damage = 0
        inventory.each do |item_id|
          item_def = world.dig("items", item_id)
          next unless item_def

          weapon_damage = item_def["weapon_damage"] || 0
          max_damage = weapon_damage if weapon_damage > max_damage
        end
        max_damage
      end

      # Get total defense bonus from armor/shields
      def get_defense_bonus(inventory)
        total_defense = 0
        inventory.each do |item_id|
          item_def = world.dig("items", item_id)
          next unless item_def

          defense_bonus = item_def["defense_bonus"] || 0
          total_defense += defense_bonus
        end
        total_defense
      end

      def success(message)
        { success: true, response: message }
      end

      def failure(message)
        { success: false, response: message }
      end
  end
end
