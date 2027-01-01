# frozen_string_literal: true

module ClassicGame
  # Everything one player can see and do now, as plain data. Whoever shows a
  # game reads this and never the state itself.
  class View < BaseHandler
    class << self
      def of(state, player_id)
        new(state: state, player_id: player_id).to_h
      end

      # For whoever builds or debugs a world, with what no player is told
      def for_author(state, player_id)
        of(state, player_id).merge("flags" => state.data["global_flags"], "turns" => state.turn_count)
      end

      # The reader is not listed among the players who are there
      def room(state, room_id, reader: nil)
        here = state.room_state(room_id)
        {
          "id" => room_id,
          **state.world.dig("rooms", room_id).slice("name", "description"),
          "items" => here["items"].map { |id| item(state, id) },
          "npcs" => here["npcs"].map { |id| state.thing("npcs", id) },
          "creatures" => here["creatures"].map { |id| state.thing("creatures", id) },
          "players" => (state.players_in(room_id) - [reader.to_s]).map do |id|
            { "id" => id, "name" => state.name_of(id) }
          end,
          "exits" => exits(state, room_id)
        }
      end

      def item(state, id, around = [])
        return state.thing("items", id) if around.include?(id) || !state.container_open?(id)

        inside = state.contents(id).map { |content| item(state, content, [*around, id]) }
        state.thing("items", id).merge("contents" => inside)
      end

      private

        def exits(state, room_id)
          visible = state.exits(room_id).select { |direction, _| state.exit_visible?(room_id, direction) }
          visible.map do |direction, exit|
            notes = [(exit["reveal_msg"] if exit["hidden"]),
                     (exit["unlocked_msg"] if state.exit_unlocked?(room_id, direction))]
            { "direction" => direction, "text" => notes.compact_blank.join("\n").presence }.compact
          end
        end
    end

    def to_h
      {
        "status" => state.status(player_id),
        "health" => player["health"],
        "max_health" => player["max_health"],
        "won" => state.data["won"],
        "fighting" => (fighting if player["fighting"]),
        "room" => View.room(state, room_id, reader: player_id),
        "inventory" => player["inventory"].map { |id| carried(id) },
        "actions" => actions
      }.compact
    end

    # What may be typed now: each verb, with the ids of what it can be about
    def actions
      case state.status(player_id)
      when "confirming" then alone("yes", "no")
      when "dead" then alone("restart")
      when "rolling" then alone("roll")
      when "fighting" then alone("attack", "defend", "flee", "look", "inventory").merge(fight_actions.compact_blank)
      else alone("look", "inventory", "restart").merge(free_actions.compact_blank)
      end
    end

    private

      def fighting
        id = player["fighting"]
        state.thing("creatures", id).merge("health" => state.health_percent(id))
      end

      def carried(id)
        View.item(state, id).merge("description" => world.dig("items", id, "description")).compact
      end

      def alone(*verbs)
        verbs.index_with { [] }
      end

      def fight_actions
        { "use" => player["inventory"].select { |id| world.dig("items", id, "combat_effect") }.uniq,
          "examine" => everything }
      end

      def free_actions
        containers = items_in_reach.select { |id| world.dig("items", id, "is_container") }
        open, closed = containers.partition { |id| state.container_open?(id) }
        carried = player["inventory"]
        {
          "go" => exits.keys.select { |direction| state.exit_visible?(room_id, direction) },
          "examine" => everything,
          "take" => loose_items.select { |id| takeable?(id) },
          "drop" => carried, "use" => usable_items, "open" => closed, "close" => open,
          "put" => (carried if open.any?), "give" => (carried if here["npcs"].any?),
          "talk" => here["npcs"] + here["creatures"], "attack" => here["creatures"]
        }.transform_values { |ids| ids&.uniq }
      end

      def everything
        (items_in_reach + here["npcs"] + here["creatures"]).uniq
      end
  end
end
