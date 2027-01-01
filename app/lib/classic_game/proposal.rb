# frozen_string_literal: true

module ClassicGame
  # A change that a game master makes from outside the game. It must fit the
  # world as it is, and may not put a goal out of reach that could be reached.
  # What does not fit is refused, and then nothing changes.
  #
  #   { "do" => "heal", "player" => "1", "amount" => 5 }       or "hurt"
  #   { "do" => "move", "item" => "lamp", "room" => "cellar" } or "player" => "1"
  #   { "do" => "move", "npc" => "cook", "room" => "cellar" }  or "creature"
  #   { "do" => "set_flag", "flag" => "door_open" }            or "value" => false
  #   { "do" => "say", "text" => "Thunder rolls." }
  class Proposal
    KINDS = %w[heal hurt move set_flag say].freeze

    def initialize(state, change)
      @before = state
      @state = state.copy
      @change = change.is_a?(Hash) ? change : {}
    end

    def result
      reason = catch(:refused) do
        refuse "unknown_change" unless KINDS.include?(change["do"])
        events = send(change["do"])
        refuse "goal_lost" if goal_lost?
        return { events: events + Engine.victory(state), state: state }
      end
      { events: [Event.build(@before, "refused", reason: reason)], state: @before }
    end

    private

      attr_reader :state, :change

      delegate :world, to: :state

      def refuse(reason)
        throw :refused, reason
      end

      def heal(sign = 1)
        amount = change["amount"]
        refuse "bad_amount" unless amount.is_a?(Integer) && amount.positive?

        player
        result = Engine.change_health(state: state, player_id: change["player"], change: sign * amount)
        @state = result[:state]
        result[:events].presence || refuse("nothing_changes")
      end

      def hurt
        heal(-1)
      end

      def move
        kind = %w[item npc creature].find { |one| change[one] }
        id = change[kind]
        refuse "no_such_thing" unless kind && world.dig("#{kind}s", id)
        return move_item(id) if kind == "item"

        refuse "in_a_fight" if state.fought?(id)
        NpcMovementProcessor.move(state, "#{kind}s", id, room).presence || refuse("nothing_changes")
      end

      def move_item(id)
        target = change["player"] ? player["inventory"] : state.room_state(room)["items"]
        refuse "cannot_take" if change["player"] && world.dig("items", id, "takeable") == false
        seen_in, list = whereabouts.find { |_, ids| ids.include?(id) } || refuse("not_in_play")
        refuse "nothing_changes" if list.equal?(target)

        target << list.delete_at(list.index(id))
        [(Event.build(state, "vanished", room_id: seen_in, item: state.thing("items", id)) if seen_in),
         arrival(state.thing("items", id))].compact
      end

      def arrival(item)
        return Event.build(state, "appeared", room_id: room, item: item) unless change["player"]

        Event.build(state, "received", player_id: change["player"], room_id: player["current_room"], item: item)
      end

      # Every list an item can be on, and the room where it is missed
      def whereabouts
        containers = (world["items"] || {}).select { |_, item| item["is_container"] }.keys
        world["rooms"].keys.map { |id| [id, state.room_state(id)["items"]] } +
          state.data["player_states"].values.map { |one| [one["current_room"], one["inventory"]] } +
          containers.map { |id| [nil, state.contents(id)] }
      end

      def set_flag
        flag = change["flag"]
        value = change.fetch("value", true)
        refuse "no_such_flag" unless WorldPaths.collect_refs(world).any? { |ref| ref.kind == "flag" && ref.id == flag }
        refuse "bad_value" unless [true, false].include?(value)
        refuse "nothing_changes" if state.get_flag(flag).present? == value

        state.set_flag(flag, value)
        [Event.build(state, "flag_set", flag: flag, value: value)]
      end

      def say
        refuse "no_text" if change["text"].blank?
        [Event.build(state, "narrated", text: change["text"].to_s)]
      end

      def player
        state.data["player_states"][change["player"].to_s] || refuse("no_such_player")
      end

      def room
        world["rooms"].key?(change["room"]) ? change["room"] : refuse("no_such_room")
      end

      # Only if that is proven. Health and words are the game master's own business.
      def goal_lost?
        return false if %w[heal hurt say].include?(change["do"]) || world["goal"].nil? || state.goal_reached?

        !winnable?(state) && winnable?(@before)
      end

      def winnable?(state)
        living = state.data["player_states"].keys.reject { |id| state.dead?(id) }
        living.any? { |id| Search.new(state, player: id, seconds: 3).winnable? }
      end
  end
end
