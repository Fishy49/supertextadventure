# frozen_string_literal: true

module ClassicGame
  module Handlers
    # A fight between the player and a creature. Others can fight the same
    # creature: it has one health, kept in the state.
    class CombatHandler < BaseHandler
      def handle(command)
        return engage(command[:target]) unless creature_id
        return end_without_creature unless here["creatures"].include?(creature_id)

        case command[:verb]
        when :attack then attack
        when :defend then defend
        when :flee then flee
        when :use then use(command[:target])
        when :inventory, :examine, :look then ExamineHandler.new(state: state, player_id: player_id).handle(command)
        else failure("In combat, you can: ATTACK, DEFEND, FLEE, USE [item], or EXAMINE/INVENTORY/LOOK")
        end
      end

      private

        def creature_id
          player["fighting"]
        end

        def creature
          world.dig("creatures", creature_id)
        end

        def name
          creature["name"]
        end

        # Whoever rolls higher strikes first
        def engage(target)
          return failure("Attack what?") if target.blank?

          id, found = find_creature(target)
          return failure("You don't see that creature here.") unless found

          player["fighting"] = id
          mine, its = Array.new(2) { state.rand(1..20) }
          if mine >= its
            return success("You engage the #{name} in combat!\n\nYou strike first! What do you do?\n" \
                           "Commands: ATTACK, DEFEND, FLEE, USE [item]")
          end

          creature_strikes do |damage|
            "You engage the #{name} in combat!\n\nThe #{name} strikes first!\nThe creature deals #{damage} damage!\n"
          end
        end

        def attack
          damage = blow(5 + (worn("weapon_damage").max || 0), creature["defense"] || 0)
          return creature_dies if state.wound(creature_id, damage).zero?

          creature_strikes do |answer|
            "You strike the #{name} for #{damage} damage!\n\nThe #{name} retaliates for #{answer} damage!\n"
          end
        end

        def defend
          creature_strikes(guard: 3) do |damage|
            "You raise your guard!\n\nThe #{name} attacks but you block most of the damage!\n" \
              "You take #{damage} damage. "
          end
        end

        def flee
          if state.rand(1..100) > 50
            return creature_strikes do |damage|
              "You try to flee but the #{name} blocks your escape!\nThe creature attacks you for #{damage} damage!\n"
            end
          end

          watched = creature["on_flee_msg"] || "The #{name} watches you retreat."
          player.delete("fighting")
          success("You flee from combat!\n#{watched}")
        end

        def use(target)
          return failure("Use what?") if target.blank?

          item_id, item = find_carried_item(target)
          return failure("You don't have that item.") unless item

          effect = item["combat_effect"]
          return failure("You can't use that in combat.") unless effect

          healed = state.heal(player_id, effect["amount"] || 10)
          use_up(item_id) if item.fetch("consumable", true)
          creature_strikes do |damage|
            "You use the #{item['name']}!\nYou recover #{healed} health!\n\nThe #{name} attacks for #{damage} damage!\n"
          end
        end

        # The creature's turn. The block tells it, given the damage.
        def creature_strikes(guard: 0)
          damage = blow(creature["attack"] || 5, worn("defense_bonus").sum + guard)
          story = yield damage
          health = state.hurt(player_id, damage)
          return die(story) if health.zero?

          success("#{story}Your health: #{health}/#{player['max_health']}\n\n" \
                  "What do you do? (ATTACK, DEFEND, FLEE, USE [item])")
        end

        def die(story)
          killer = name
          player.delete("fighting")
          failure("#{story}\n=== GAME OVER ===\nYou have been defeated by the #{killer}!\n\nType RESTART to try again.")
        end

        def blow(strength, protection)
          [strength + state.rand(-2..2) - protection, 1].max
        end

        def worn(bonus)
          player["inventory"].filter_map { |id| world.dig("items", id, bonus) }
        end

        # Another player can kill the creature first
        def end_without_creature
          gone = "The #{name} is gone. The fight is over."
          player.delete("fighting")
          success(gone)
        end

        def creature_dies
          lines = [creature["on_defeat_msg"] || "The #{name} collapses!"]
          loot = creature["loot"] || []
          here["items"].concat(loot)
          lines << "The creature drops: #{state.names('items', loot).join(', ')}" if loot.any?
          lines.concat(shown_by(creature["sets_flag_on_defeat"])) if creature["sets_flag_on_defeat"]

          here["creatures"].delete(creature_id)
          player.delete("fighting")
          success(lines.join("\n"))
        end

        # Sets the flag and tells of the hidden exits it shows
        def shown_by(flag)
          shown = exits.select { |way, exit| exit["requires_flag"] == flag && !state.exit_visible?(room_id, way) }
          state.set_flag(flag, true)
          shown.flat_map { |way, exit| ["", exit["reveal_msg"] || "A new passage has been revealed to the #{way}."] }
        end
    end
  end
end
