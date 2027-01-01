# frozen_string_literal: true

module ClassicGame
  class Search
    # A world without what has no bearing on its goal, so that far fewer
    # games are left to play. Starts from the goal and every exit, and keeps
    # what those need, what gives it, what that needs, and so on.
    class Slice
      STRENGTH = %w[weapon_damage defense_bonus combat_effect].freeze

      attr_reader :world

      def initialize(world)
        @world = world.deep_dup
        @refs = WorldPaths.collect_refs(@world)
        @needs = Hash.new { |needs, thing| needs[thing] = [] }
        link
        @kept = Set.new
        keep("world")
        cut
      end

      # Health and weapons only matter if there is something to kill
      def fights?
        @kept.include?("fight")
      end

      # How often a player has done something in a room only matters where a
      # creature waits for that, and only until it attacks
      def counts
        @counts ||= { "room_actions" => caps("moves"), "room_entries" => caps("room_entries") }
      end

      # A patrol that is held up goes on counting
      def longest_stop(id)
        entity = section("npcs")[id] || section("creatures")[id]
        entity.dig("movement", "schedule").map { |stop| stop["duration"] || 1 }.max + 1
      end

      private

        attr_reader :needs, :refs

        def caps(condition)
          section("creatures").each_with_object({}) do |(id, creature), rooms|
            limit = creature.dig("attack_condition", condition)
            haunts(id).each { |room| rooms[room] = [rooms[room] || 0, limit].max } if limit
          end
        end

        def haunts(id)
          patrolled = refs.select { |ref| ref.kind == "room" && keys(ref).first(3) == ["creatures", id, "movement"] }
          patrolled.map(&:id) + section("rooms").select { |_, room| room["creatures"]&.include?(id) }.keys
        end

        def keep(thing)
          needs[thing].each { |other| keep(other) } if @kept.add?(thing)
        end

        def link
          refs.each { |ref| link_ref(ref, owner(ref)) }
          section("npcs").each do |id, npc|
            (npc.dig("dialogue", "topics") || {}).each_key { |topic| needs["topic #{id} #{topic}"] << "npc #{id}" }
          end
          section("items").each { |id, item| link_item("item #{id}", item) }
          section("creatures").each do |id, creature|
            needs["creature #{id}"].push("foe #{id}", "fight")
            needs["world"] << "foe #{id}" if creature["hostile"]
            needs["fight"] << "creature #{id}" if creature["hostile"]
          end
        end

        # The one who gives a thing is needed for it. Who asks for a thing needs it.
        def link_ref(ref, owner)
          targets(ref).each do |target|
            gives = %w[set place].include?(ref.mode) || ref.kind == "topic"
            needs[target] << owner if gives || ref.path.end_with?(".accepts_item")
            needs[foe(owner)] << target unless gives
          end
        end

        def link_item(thing, item)
          roll = item["dice_roll"] || {}
          needs[thing] << "flag #{roll.dig('on_success', 'sets_flag')}"
          opens = [item["reveals_exit"], item.dig("on_examine", "reveals_exit"), item["unlock_item"],
                   *roll.values_at("on_success", "on_failure").map { |outcome| outcome && outcome["unlocks_exit"] }]
          needs["world"] << thing if opens.any?
          needs["fight"] << thing if item.values_at(*STRENGTH).any? || item.dig("on_use", "type") == "heal"
        end

        def owner(ref)
          section, id, _, part, topic = keys(ref)
          return "world" if %w[meta goal rooms].include?(section)

          part == "topics" ? "topic #{id} #{topic}" : "#{section.singularize} #{id}"
        end

        def targets(ref)
          return ["#{ref.kind} #{ref.id}"] unless ref.kind == "topic"

          (ref.scope == "npc" ? [keys(ref)[1]] : section("npcs").keys).map { |npc| "topic #{npc} #{ref.id}" }
        end

        def keys(ref)
          ref.trail.map(&:last)
        end

        def cut
          refs.each { |ref| ref.remove if ref.kind != "room" && targets(ref).none? { |thing| kept?(thing) } }
          %w[items npcs creatures].each do |name|
            section(name).select! { |id, _| kept?("#{name.singularize} #{id}") }
          end
          section("npcs").each do |id, npc|
            npc.dig("dialogue", "topics")&.select! { |topic, _| kept?("topic #{id} #{topic}") }
          end
        end

        def kept?(thing)
          @kept.include?(thing) || @kept.include?(foe(thing))
        end

        # A creature that may attack is there, even if nobody needs to kill it
        def foe(thing)
          thing.sub(/\Acreature /, "foe ")
        end

        def section(name)
          world[name] || {}
        end
    end
  end
end
