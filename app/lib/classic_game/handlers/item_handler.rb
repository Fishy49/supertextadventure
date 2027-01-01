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
            exit_direction = find_exit_by_keyword_or_direction(modifier)
            if exit_direction && !unlocks?(item_def["on_use"], exit_here(exit_direction))
              return handle_use_on_exit(item_id, item_def, exit_direction)
            end
          end

          # Check if item triggers a dice roll
          return handle_dice_roll_trigger(item_id, item_def) if item_def["dice_roll"]

          # Check if item reveals an exit
          return handle_reveal_exit(item_id, item_def, item_def["reveals_exit"]) if item_def["reveals_exit"]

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
          direction = find_exit_by_keyword_or_direction(name)
          target = exit_here(direction) if direction
          target ||= find_item(name).last || find_npc(name).last || find_creature(name).last
          return false unless target

          unlocks?(use_action, target) || all_locks.none? { |lock| unlocks?(use_action, lock) }
        end

        def unlocks?(use_action, lock)
          flag = use_action && use_action["type"] == "unlock" && use_action["sets_flag"]
          flag.present? && lock.is_a?(Hash) && [lock["requires_flag"], lock["unlock_flag"]].include?(flag)
        end

        def all_locks
          exits = world["rooms"].values.flat_map { |room| (room["exits"] || {}).values }
          exits + (world["items"] || {}).values
        end

        def exit_here(direction)
          room.dig("exits", direction.to_s)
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

        def handle_reveal_exit(_item_id, _item_def, reveal_data)
          direction = reveal_data["direction"]
          message = reveal_data["message"] || "You notice something new!"

          # Check if exit exists in current room
          exit_data = room.dig("exits", direction.to_s) || room.dig("exits", direction.to_sym)
          return failure("Nothing happens.") unless exit_data

          # Check if already revealed
          return failure("You've already discovered that.") if state.exit_revealed?(room_id, direction)

          # Reveal the exit
          state.reveal_exit(room_id, direction)

          success(message)
        end

        def handle_use_on_exit(item_id, item_def, direction)
          # Get the exit data
          exit_data = room.dig("exits", direction.to_s) || room.dig("exits", direction.to_sym)

          return failure("You can't go that way.") unless exit_data
          return failure("That won't do anything.") if exit_data.is_a?(String)

          # Check if this exit accepts this item
          use_item = exit_data["use_item"]
          return failure("You can't use that there.") unless use_item == item_id

          # Check if already unlocked
          return failure("That won't do anything.") if state.exit_unlocked?(room_id, direction)

          # Unlock the exit
          on_unlock_msg = exit_data["on_unlock"] || "You use the #{item_def['name']}."

          # Without permanently_unlock the exit opens for one passage
          state.unlock_exit(room_id, direction, once: !exit_data["permanently_unlock"])

          # Consume item if specified
          use_up(item_id) if exit_data["consume_item"]

          # Set flag if specified
          state.set_flag(exit_data["sets_flag"], true) if exit_data["sets_flag"]

          success(on_unlock_msg)
        end
    end
  end
end
