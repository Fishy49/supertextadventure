# frozen_string_literal: true

module ClassicGame
  module Handlers
    # A fight between the player and a creature. Others can fight the same
    # creature: it has one health, kept in the state.
    class CombatHandler < BaseHandler
      def handle(command)
        return engage(command[:target]) unless creature_id
        return fight_over unless here["creatures"].include?(creature_id)

        case command[:verb]
        when :attack then attack
        when :defend then [fight("guarded"), *creature_strikes("guarded")]
        when :flee then flee
        when :use then use(command[:target])
        when :inventory, :examine, :look then ExamineHandler.new(state: state, player_id: player_id).handle(command)
        else refuse(:fighting)
        end
      end

      private

        def creature_id
          player["fighting"]
        end

        def creature
          world.dig("creatures", creature_id)
        end

        def fight(type, **facts)
          event(type, creature: state.thing("creatures", creature_id), **facts)
        end

        # Whoever rolls higher strikes first
        def engage(target)
          return refuse(:attack_what) if target.blank?

          id, = find_creature(target)
          return refuse(:no_creature) unless id

          player["fighting"] = id
          mine, its = Array.new(2) { state.rand(1..20) }
          return [fight("engaged", first: true)] if mine >= its

          [fight("engaged", first: false), *creature_strikes("engaged")]
        end

        def attack
          damage = blow(5 + (worn("weapon_damage").max || 0), creature["defense"] || 0)
          return creature_dies if state.wound(creature_id, damage).zero?

          [fight("struck", damage: damage), *creature_strikes("struck")]
        end

        def flee
          return creature_strikes("cornered") if state.rand(1..100) > 50

          fled = fight("fled", text: creature["on_flee_msg"])
          player.delete("fighting")
          [fled]
        end

        def use(target)
          return refuse(:use_what) if target.blank?

          item_id, item_def = find_carried_item(target)
          return refuse(:no_such_item) unless item_def

          effect = item_def["combat_effect"]
          return refuse(:no_use_in_fight) unless effect

          healed = state.heal(player_id, effect["amount"] || 10)
          use_up(item_id) if item_def.fetch("consumable", true)
          [event("used", item: item(item_id), healed: healed), *creature_strikes("used")]
        end

        # The creature's turn, after what the player did
        def creature_strikes(after)
          damage = blow(creature["attack"] || 5, worn("defense_bonus").sum + (after == "guarded" ? 3 : 0))
          health = state.hurt(player_id, damage)
          hurt = fight("hurt", after: after, damage: damage, health: health, max_health: player["max_health"])
          return [hurt] if health.positive?

          died = fight("died")
          player.delete("fighting")
          [hurt, died]
        end

        def blow(strength, protection)
          [strength + state.rand(-2..2) - protection, 1].max
        end

        def worn(bonus)
          player["inventory"].filter_map { |id| world.dig("items", id, bonus) }
        end

        # Another player can kill the creature first
        def fight_over
          over = fight("fight_over")
          player.delete("fighting")
          [over]
        end

        def creature_dies
          loot = creature["loot"] || []
          here["items"].concat(loot)
          slain = fight("slain", text: creature["on_defeat_msg"], loot: loot.map { |id| item(id) })
          shown = creature["sets_flag_on_defeat"] ? shown_by(creature["sets_flag_on_defeat"]) : []

          here["creatures"].delete(creature_id)
          player.delete("fighting")
          [slain, *shown]
        end

        # Sets the flag and tells of the hidden exits it shows
        def shown_by(flag)
          shown = exits.select { |way, exit| exit["requires_flag"] == flag && !state.exit_visible?(room_id, way) }
          state.set_flag(flag, true)
          shown.map { |way, exit| event("exit_shown", exit: way, text: exit["reveal_msg"]) }
        end
    end
  end
end
