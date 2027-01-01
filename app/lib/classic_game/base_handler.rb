# frozen_string_literal: true

module ClassicGame
  class BaseHandler
    attr_reader :game, :user_id

    def initialize(game:, user_id:)
      @game = game
      @user_id = user_id
    end

    delegate :world_snapshot, to: :game

    def handle(command)
      raise NotImplementedError, "Subclasses must implement #handle"
    end

    protected

      # Get current player state
      def player_state
        @player_state ||= game.player_state(user_id)
      end

      # Update player state
      def update_player_state(new_state)
        game.update_player_state(user_id, new_state)
        @player_state = new_state
      end

      # Get current room definition from world snapshot
      def current_room_def
        world_snapshot.dig("rooms", player_state["current_room"])
      end

      # Get current room state (items/npcs present)
      def current_room_state
        @current_room_state ||= game.room_state(player_state["current_room"])
      end

      # Update room state
      def update_room_state(room_id, new_state)
        game.update_room_state(room_id, new_state)
        @current_room_state = new_state if room_id == player_state["current_room"]
      end

      def find_exit_by_keyword_or_direction(target)
        target_lower = target.to_s.downcase
        exits = current_room_def["exits"] || {}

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
      def find_item(name_or_id, among: reachable_items)
        find_thing(name_or_id, among, world_snapshot["items"])
      end

      def find_carried_item(name_or_id)
        find_item(name_or_id, among: player_state["inventory"])
      end

      # NPCs and creatures are only ever looked for in the current room
      def find_npc(name_or_id)
        find_thing(name_or_id, current_room_state["npcs"], world_snapshot["npcs"])
      end

      def find_creature(name_or_id)
        find_thing(name_or_id, current_room_state["creatures"], world_snapshot["creatures"])
      end

      def find_thing(name_or_id, ids, definitions)
        return [nil, nil] if name_or_id.blank?

        present = Array(ids).filter_map { |id| [id, definitions[id]] if definitions&.dig(id) }
        present.assoc(name_or_id) || present.find { |_, thing| Naming.called?(thing, name_or_id) } || [nil, nil]
      end

      def reachable_items
        with_open_contents((current_room_state["items"] || []) + (player_state["inventory"] || []))
      end

      def items_in_room
        with_open_contents(current_room_state["items"] || [])
      end

      def with_open_contents(item_ids)
        item_ids + item_ids.flat_map { |id| get_all_items_in_container(id) }
      end

      # Get all items inside a container recursively
      def get_all_items_in_container(container_id)
        container_def = world_snapshot.dig("items", container_id)
        return [] unless container_def&.dig("is_container")
        return [] unless game.container_open?(container_id)

        result = []
        contents = game.container_contents(container_id)

        contents.each do |item_id|
          result << item_id
          # Recursively get items from nested containers
          result += get_all_items_in_container(item_id)
        end

        result
      end

      def without_one(item_ids, item_id)
        Containers.without_one(item_ids || [], item_id)
      end

      def use_up(item_id)
        return remove_from_room(item_id) unless item?(item_id)

        update_player_state(player_state.merge("inventory" => without_one(player_state["inventory"], item_id)))
      end

      # Takes the item off the floor, or out of the open container it is in
      def remove_from_room(item_id)
        unless current_room_state["items"]&.include?(item_id)
          container_id = find_item_container(item_id)
          return container_id && game.remove_from_container(container_id, item_id)
        end

        new_room_state = current_room_state.merge("modified" => true)
        new_room_state["items"] = without_one(new_room_state["items"], item_id)
        update_room_state(player_state["current_room"], new_room_state)
      end

      def find_item_container(item_id)
        items_in_room.find do |id|
          world_snapshot.dig("items", id, "is_container") && game.container_open?(id) &&
            game.container_contents(id).include?(item_id)
        end
      end

      # Check if item is in player's inventory
      def item?(item_id)
        player_state["inventory"]&.include?(item_id)
      end

      # Check if creature is in current room
      def creature_in_room?(creature_id)
        current_room_state["creatures"]&.include?(creature_id)
      end

      # Check if player is in active combat
      def in_combat?
        player_state.dig("combat", "active") == true
      end

      # Check if in combat with specific creature
      def in_combat_with?(creature_id)
        in_combat? && player_state.dig("combat", "creature_id") == creature_id
      end

      # Get total weapon damage from inventory
      def get_weapon_damage(inventory)
        max_damage = 0
        inventory.each do |item_id|
          item_def = world_snapshot.dig("items", item_id)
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
          item_def = world_snapshot.dig("items", item_id)
          next unless item_def

          defense_bonus = item_def["defense_bonus"] || 0
          total_defense += defense_bonus
        end
        total_defense
      end

      # Check if a dice roll is pending
      def pending_roll?
        player_state["pending_roll"].present?
      end

      # Execute directives from a dice roll branch (on_success or on_failure)
      def execute_roll_directives(branch, room_id)
        game.set_flag(branch["sets_flag"], true) if branch["sets_flag"]

        if branch["unlocks_dialogue"]
          topic = branch["unlocks_dialogue"]["topic"]
          game.set_flag("dialogue_unlocked_#{topic}", true)
        end

        return unless branch["unlocks_exit"]

        direction = branch["unlocks_exit"]["direction"]
        exit_room = branch["unlocks_exit"]["room"] || room_id
        game.unlock_exit(exit_room, direction)
      end

      # Success response
      def success(message, state_changes: {})
        {
          success: true,
          response: message,
          state_changes: state_changes
        }
      end

      # Failure response
      def failure(message)
        {
          success: false,
          response: message,
          state_changes: {}
        }
      end
  end
end
