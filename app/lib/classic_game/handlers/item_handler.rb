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
          return failure("Take what?") if target.blank?
          return take_all if %w[all everything].include?(target)

          carried_contents = player["inventory"].flat_map { |id| state.contents_in_reach(id) }
          item_id, item_def = find_item(target, among: with_contents(here["items"]) + carried_contents)
          return failure("You don't see that here.") unless item_def
          return failure(item_def["cant_take_msg"] || "You can't take that.") unless item_def.fetch("takeable", true)

          take_one(item_id, places)
          player["inventory"] << item_id
          success("You take the #{item_def['name']}.")
        end

        def take_all
          items = here["items"].select { |id| world.dig("items", id)&.fetch("takeable", true) }
          return failure("There is nothing here to take.") if items.empty?

          success(items.map { |id| handle_take(id)[:response] }.join("\n"))
        end

        def handle_drop(target)
          return failure("Drop what?") if target.blank?

          item_id, item_def = find_carried_item(target)
          return failure("You don't have that.") unless item_def

          take_one(item_id, [player["inventory"]])
          here["items"] << item_id
          success("You drop the #{item_def['name']}.")
        end

        def handle_use(item_target, modifier)
          return failure("Use what?") unless item_target

          # Find the item
          item_id, item_def = find_usable_item(item_target)
          return failure("You don't have that item.") unless item_def

          # First check if using item on an exit (by direction or keyword)
          if modifier
            exit_direction = find_exit(modifier)
            if exit_direction && !unlocks?(item_def["on_use"], exits[exit_direction])
              return handle_use_on_exit(item_id, item_def, exit_direction)
            end
          end

          # Check if item triggers a dice roll
          return handle_dice_roll_trigger(item_id, item_def) if item_def["dice_roll"]

          # Check if item reveals an exit
          return handle_reveal_exit(item_def["reveals_exit"]) if item_def["reveals_exit"]

          # Check if it has a use action
          use_action = item_def["on_use"]

          return failure("You can't use that here.") if use_action.nil?

          # Handle different types of use actions
          case use_action["type"]
          when "unlock"
            handle_unlock(item_def, use_action, modifier)
          when "message"
            success(use_action["text"])
          when "heal"
            handle_heal(item_id, item_def, use_action)
          when "script"
            # For future: custom script execution
            failure("That doesn't do anything right now.")
          else
            failure("You can't use that here.")
          end
        end

        # What the player carries, or a fixed thing in the room such as a lever
        def find_usable_item(name_or_id)
          fixed = with_contents(here["items"]).select { |id| world.dig("items", id, "takeable") == false }
          find_item(name_or_id, among: player["inventory"] + fixed)
        end

        def handle_unlock(item_def, use_action, modifier)
          if use_action["requires_target"]
            return failure("Use the #{item_def['name']} on what?") if modifier.blank?
            return failure("You can't use that there.") unless unlock_target?(use_action, modifier)
          end

          state.set_flag(use_action["sets_flag"], true) if use_action["sets_flag"]
          success(use_action["success_msg"] || "You use the #{item_def['name']}.")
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
          health = player["health"]
          player["health"] = [health + (use_action["amount"] || 5), player["max_health"]].min
          use_up(item_id) if item_def["consumable"]

          healed = player["health"] - health
          success(use_action["text"] || "You use the #{item_def['name']} and recover #{healed} health!")
        end

        def handle_dice_roll_trigger(item_id, item_def)
          roll_data = item_def["dice_roll"]

          unless roll_data["on_success"] && roll_data["on_failure"]
            return failure("Invalid world data: dice roll missing on_success or on_failure.")
          end

          # Prevent re-triggering a roll whose success flag is already set
          success_flag = roll_data.dig("on_success", "sets_flag")
          if success_flag && state.get_flag(success_flag)
            completed_msg = roll_data["completed_message"] || "Nothing happens."
            return success(completed_msg)
          end

          player["pending_roll"] = roll_data.merge("source_item" => item_id)
          attempt_message = roll_data["attempt_message"] ||
                            "You attempt the action... Roll to determine the outcome."
          success("#{attempt_message}\nType ROLL to roll the dice.")
        end

        def handle_reveal_exit(reveal)
          return success(reveal["message"] || "You notice something new!") if reveal_exit(reveal["direction"])

          failure(exits.key?(reveal["direction"]) ? "You've already discovered that." : "Nothing happens.")
        end

        # Without permanently_unlock the exit opens for one passage
        def handle_use_on_exit(item_id, item_def, direction)
          exit = exits[direction]
          return failure("You can't use that there.") unless exit["use_item"] == item_id
          return failure("That won't do anything.") if state.exit_unlocked?(room_id, direction)

          state.unlock_exit(room_id, direction, once: !exit["permanently_unlock"])
          use_up(item_id) if exit["consume_item"]
          state.set_flag(exit["sets_flag"], true) if exit["sets_flag"]

          success(exit["on_unlock"] || "You use the #{item_def['name']}.")
        end
    end
  end
end
