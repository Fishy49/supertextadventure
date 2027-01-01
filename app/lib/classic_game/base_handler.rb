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

      # Everything in reach except what the player holds
      def loose_items
        with_contents(here["items"]) + player["inventory"].flat_map { |id| state.contents_in_reach(id) }
      end

      # What the player carries, or a fixed thing in the room such as a lever
      def usable_items
        player["inventory"] + with_contents(here["items"]).reject { |id| takeable?(id) }
      end

      def takeable?(item_id)
        world.dig("items", item_id, "takeable") != false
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

      def contents(container_id)
        state.contents(container_id).map { |id| item(id) }
      end

      def event(type, **facts)
        Event.build(state, type, player_id: player_id, room_id: room_id, **facts)
      end

      def looked(**facts)
        event("looked", room: View.room(state, room_id, reader: player_id), **facts)
      end

      def item(item_id)
        state.thing("items", item_id)
      end

      def refuse(reason, **facts)
        [event("refused", reason: reason.to_s, **facts)]
      end
  end
end
