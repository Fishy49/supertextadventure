# frozen_string_literal: true

module ClassicGame
  class WorldLinter
    # Finds keys a player can lose for good.
    module Keys
      private

        # A player at the exit without its key must be able to go and get it.
        def lint_key_left_behind(rid, direction, key, path)
          return if opened_by_dice?(rid, direction)

          homes = rooms_holding("item", key)
          return if homes.empty? || homes.intersect?(rooms_from(rid, without_key: key))
          return unless rooms_from(section("meta")["starting_room"], without_key: key).include?(rid)

          report("warn", "exit.key_left_behind", path,
                 "A player can reach exit #{direction} without \"#{entity_name('item', key)}\" " \
                 "and then has no way to go and get it.")
        end

        def lint_used_up_key(direction, exit_def, base)
          key = exit_def["use_item"]
          return unless truthy?(key) && truthy?(exit_def["consume_item"])

          uses = @refs.select { |r| r.kind == "item" && r.id == key && !r.path.start_with?("#{base}.") }
          needed, placed = uses.partition { |r| r.mode != "place" }
          return if needed.empty? || placed.size > 1

          report("warn", "exit.uses_up_needed_item", "#{base}.consume_item",
                 "Exit #{direction} uses up \"#{entity_name('item', key)}\", " \
                 "which is also needed at #{needed.map(&:path).min}.")
        end

        # A dice roll can open the exit as well. Without a room it opens one wherever it is rolled.
        def opened_by_dice?(rid, direction)
          @dice_exits ||= section("items").values.product(%w[on_success on_failure]).map do |item, outcome|
            WorldPaths.dig(item, "dice_roll.#{outcome}.unlocks_exit")
          end
          @dice_exits.any? { |ex| ex.is_a?(Hash) && ex["direction"] == direction && [nil, rid].include?(ex["room"]) }
        end

        def key_field_of(exit_def)
          truthy?(exit_def["use_item"]) ? "use_item" : "requires"
        end

        def key_of(exit_def)
          exit_def[key_field_of(exit_def)]
        end

        # The rooms a thing can be found in, through containers, loot and gifts.
        def rooms_holding(type, id, seen = Set.new)
          return Set.new unless seen.add?([type, id])

          holders = @refs.select { |r| r.kind == type && r.id == id && r.mode == "place" }.map(&:segments)
          holders.reduce(roaming_rooms(type, id)) do |rooms, (collection, holder)|
            rooms | (collection == "rooms" ? [holder] : rooms_holding(WorldPaths::SINGULAR[collection], holder, seen))
          end
        end

        def roaming_rooms(type, id)
          base = "#{type}s.#{id}.movement."
          @refs.select { |r| r.kind == "room" && r.path.start_with?(base) && r.path.end_with?(".room", ".destination") }
               .to_set(&:id)
        end
    end
  end
end
