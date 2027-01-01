# frozen_string_literal: true

module ClassicGame
  module Handlers
    class ItemHandler < BaseHandler
      def handle(command)
        case command[:verb]
        when :take then handle_take(command[:target])
        when :drop then handle_drop(command[:target])
        when :use then handle_use(command[:target], command[:modifier])
        end
      end

      private

        def handle_take(target)
          return refuse(:take_what) if target.blank?
          return take_all if %w[all everything].include?(target)

          carried_contents = player["inventory"].flat_map { |id| state.contents_in_reach(id) }
          item_id, item_def = find_item(target, among: with_contents(here["items"]) + carried_contents)
          return refuse(:not_here) unless item_def
          return refuse(:cannot_take, text: item_def["cant_take_msg"]) unless item_def.fetch("takeable", true)

          take([item_id])
        end

        def take_all
          item_ids = here["items"].select { |id| world.dig("items", id)&.fetch("takeable", true) }
          item_ids.any? ? take(item_ids) : refuse(:nothing_to_take)
        end

        def take(item_ids)
          item_ids.each { |id| player["inventory"] << take_one(id, places) }
          [event("took", items: item_ids.map { |id| item(id) })]
        end

        def handle_drop(target)
          return refuse(:drop_what) if target.blank?

          item_id, = find_carried_item(target)
          return refuse(:not_carried) unless item_id

          take_one(item_id, [player["inventory"]])
          here["items"] << item_id
          [event("dropped", item: item(item_id))]
        end

        def handle_use(target, modifier)
          return refuse(:use_what) unless target

          item_id, item_def = find_usable_item(target)
          return refuse(:nothing_to_use) unless item_def

          use_action = item_def["on_use"]
          direction = find_exit(modifier) if modifier
          return handle_use_on_exit(item_id, direction) if direction && !unlocks?(use_action, exits[direction])
          return handle_dice_roll_trigger(item_id, item_def) if item_def["dice_roll"]
          return handle_reveal_exit(item_def["reveals_exit"]) if item_def["reveals_exit"]

          case use_action&.dig("type")
          when "unlock" then handle_unlock(item_id, use_action, modifier)
          when "message" then used(item_id, use_action["text"])
          when "heal" then handle_heal(item_id, item_def, use_action)
          else refuse(:no_use_here)
          end
        end

        def used(item_id, text, **facts)
          [event("used", item: item(item_id), text: text, **facts)]
        end

        # What the player carries, or a fixed thing in the room such as a lever
        def find_usable_item(name_or_id)
          fixed = with_contents(here["items"]).select { |id| world.dig("items", id, "takeable") == false }
          find_item(name_or_id, among: player["inventory"] + fixed)
        end

        def handle_unlock(item_id, use_action, modifier)
          if use_action["requires_target"]
            return refuse(:use_on_what, item: item(item_id)) if modifier.blank?
            return refuse(:no_use_there) unless unlock_target?(use_action, modifier)
          end

          state.set_flag(use_action["sets_flag"], true) if use_action["sets_flag"]
          used(item_id, use_action["success_msg"])
        end

        # The target must be here and be what the flag unlocks. A flag that
        # unlocks no exit or container may be used on anything that is here.
        def unlock_target?(use_action, name)
          target = exits[find_exit(name)] || (find_item(name) || find_npc(name) || find_creature(name))&.last
          return false unless target

          unlocks?(use_action, target) || all_locks.none? { |lock| unlocks?(use_action, lock) }
        end

        def unlocks?(use_action, lock)
          flag = use_action && use_action["type"] == "unlock" && use_action["sets_flag"]
          flag.present? && [lock["requires_flag"], lock["unlock_flag"]].include?(flag)
        end

        def all_locks
          world["rooms"].keys.flat_map { |id| state.exits(id).values } + (world["items"] || {}).values
        end

        def handle_heal(item_id, item_def, use_action)
          healed = state.heal(player_id, use_action["amount"] || 5)
          use_up(item_id) if item_def["consumable"]
          used(item_id, use_action["text"], healed: healed)
        end

        def handle_dice_roll_trigger(item_id, item_def)
          roll_data = item_def["dice_roll"]

          return refuse(:broken_dice) unless roll_data["on_success"] && roll_data["on_failure"]

          # A roll that was won once is not rolled again
          success_flag = roll_data.dig("on_success", "sets_flag")
          if success_flag && state.get_flag(success_flag)
            return [event("already_done", item: item(item_id), text: roll_data["completed_message"])]
          end

          player["pending_roll"] = roll_data.merge("source_item" => item_id)
          [event("attempted", item: item(item_id), text: roll_data["attempt_message"])]
        end

        def handle_reveal_exit(reveal)
          direction = reveal["direction"]
          return refuse(exits.key?(direction) ? :exit_known : :nothing_happens) unless reveal_exit(direction)

          [event("exit_shown", exit: direction, text: reveal["message"])]
        end

        # Without permanently_unlock the exit opens for one passage
        def handle_use_on_exit(item_id, direction)
          exit = exits[direction]
          return refuse(:no_use_there) unless exit["use_item"] == item_id
          return refuse(:no_effect) if state.exit_unlocked?(room_id, direction)

          state.unlock_exit(room_id, direction, once: !exit["permanently_unlock"])
          use_up(item_id) if exit["consume_item"]
          state.set_flag(exit["sets_flag"], true) if exit["sets_flag"]

          used(item_id, exit["on_unlock"], exit: direction)
        end
    end
  end
end
