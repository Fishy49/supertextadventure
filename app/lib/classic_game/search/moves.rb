# frozen_string_literal: true

module ClassicGame
  class Search
    # The commands worth trying in a state: what the view offers, without what
    # changes nothing, and with what to ask about and what to use a thing on.
    class Moves < BaseHandler
      def initialize(state:, player_id:, fights:)
        super(state: state, player_id: player_id)
        @fights = fights
      end

      # A fight that nothing depends on is only there to get out of
      def to_a
        return ["flee"] if state.status(player_id) == "fighting" && !@fights

        View.new(state: state, player_id: player_id).actions.flat_map { |verb, ids| commands(verb, ids) }.uniq
      end

      private

        def commands(verb, ids)
          case verb
          when "inventory", "restart", "defend" then []
          when "drop" then way_back? ? [] : each(verb, ids)
          when "look" then patrols? ? ["look"] : []
          when "attack" then @fights ? alone_or_each(verb, ids) : []
          when "examine" then each(verb, ids.select { |id| item_at(id, "on_examine", "reveals_exit") })
          when "close" then each(verb, ids & lockable)
          when "put" then lockable.map { |box| "put #{item_at(box, 'unlock_item')} in #{box}" }
          when "give" then here["npcs"].map { |npc| "give #{world.dig('npcs', npc, 'accepts_item')} to #{npc}" }
          when "talk" then here["npcs"].flat_map { |id| questions(id) }
          when "use" then player["fighting"] ? each(verb, ids) : ids.flat_map { |id| uses(id) }
          else alone_or_each(verb, ids)
          end
        end

        def alone_or_each(verb, ids)
          ids.any? ? each(verb, ids) : [verb]
        end

        def each(verb, ids)
          ids.map { |id| "#{verb} #{id}" }
        end

        def uses(id)
          targets = exits.select { |_, exit| exit["use_item"] == id }.keys
          anything = [*exits.keys, *items_in_reach, *here["npcs"], *here["creatures"]]
          targets |= anything if item_at(id, "on_use", "requires_target")
          ["use #{id}", *targets.map { |target| "use #{id} on #{target}" }]
        end

        def questions(id)
          dialogue = world.dig("npcs", id, "dialogue") || {}
          ["talk to #{id}", *(dialogue["topics"] || {}).keys.map { |topic| "ask #{id} about #{topic}" }]
        end

        # Only these can shut something away for good: with their own key inside
        def lockable
          items_in_reach.select { |id| item_at(id, "locked") && item_at(id, "unlock_item") }
        end

        # Dropping a thing can only hurt if the next step may lead away from it for good
        def way_back?
          exits.each_value.all? do |exit|
            state.exits(exit["to"]).any? { |way, back| back["to"] == room_id && stays_open?(exit["to"], way, back) }
          end
        end

        def stays_open?(room, way, exit)
          return true if state.data["unlocked_exits"]["#{room}_#{way}"] == true
          return false if exit["use_item"] || exit["requires"] || !state.exit_visible?(room, way)

          exit["requires_flag"].nil? || state.get_flag(exit["requires_flag"])
        end

        def patrols?
          [world["npcs"], world["creatures"]].compact.flat_map(&:values).any? { |one| one["movement"] }
        end

        def item_at(id, *keys)
          world.dig("items", id, *keys)
        end
    end
  end
end
