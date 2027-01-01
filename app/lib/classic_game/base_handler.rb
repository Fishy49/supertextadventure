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

      def find_exit_by_keyword_or_direction(target)
        target_lower = target.to_s.downcase
        exits = room["exits"] || {}

        # First, check if it's a direct direction match
        exits.each_key do |direction|
          return direction if direction.to_s.downcase == target_lower
        end

        # Then check exit keywords, an exact one before one that only shares words
        keywords = exits.transform_values { |exit_data| exit_data.is_a?(Hash) ? Array(exit_data["keywords"]) : [] }
        named = keywords.find { |_, words| words.any? { |word| word.downcase == target_lower } } ||
                keywords.find { |_, words| Naming.called?({ "keywords" => words }, target_lower) }
        return named.first if named

        # Finally, check if it's a common direction abbreviation
        direction_map = {
          "n" => "north", "s" => "south", "e" => "east", "w" => "west",
          "ne" => "northeast", "nw" => "northwest", "se" => "southeast", "sw" => "southwest",
          "u" => "up", "d" => "down"
        }

        if direction_map[target_lower]
          full_direction = direction_map[target_lower]
          return full_direction if exits.key?(full_direction) || exits.key?(full_direction.to_sym)
        end

        nil
      end

      # Find an item in reach by ID or name, or only among the given item IDs
      def find_item(name_or_id, among: items_in_reach)
        find_thing(name_or_id, among, world["items"])
      end

      def find_carried_item(name_or_id)
        find_item(name_or_id, among: player["inventory"])
      end

      # NPCs and creatures are only ever looked for in the current room
      def find_npc(name_or_id)
        find_thing(name_or_id, here["npcs"], world["npcs"])
      end

      def find_creature(name_or_id)
        find_thing(name_or_id, here["creatures"], world["creatures"])
      end

      def find_thing(name_or_id, ids, definitions)
        return [nil, nil] if name_or_id.blank?

        present = Array(ids).filter_map { |id| [id, definitions[id]] if definitions&.dig(id) }
        present.assoc(name_or_id) || present.find { |_, thing| Naming.called?(thing, name_or_id) } || [nil, nil]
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
