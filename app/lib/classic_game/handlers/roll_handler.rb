# frozen_string_literal: true

module ClassicGame
  module Handlers
    class RollHandler < BaseHandler
      def handle(command)
        return failure("Nothing to roll for.") unless player["pending_roll"]
        return failure("You need to ROLL first. Type ROLL to roll the dice.") unless command[:verb] == :roll

        resolve_roll(player.delete("pending_roll"))
      end

      private

        def resolve_roll(roll_spec)
          result = DiceRoll.new(roll_spec["dice"] || "1d20", random: state)
          succeeded = result.total >= roll_spec["dc"]
          branch = roll_spec[succeeded ? "on_success" : "on_failure"]

          execute_directives(branch)
          use_up(roll_spec["source_item"]) if should_consume?(roll_spec, succeeded)

          success("You rolled a #{result.total}. #{succeeded ? 'Success!' : 'Failed.'}\n#{branch['message']}")
            .merge(dice_roll: result)
        end

        def execute_directives(branch)
          state.set_flag(branch["sets_flag"], true) if branch["sets_flag"]
          state.set_flag("dialogue_unlocked_#{branch['unlocks_dialogue']['topic']}", true) if branch["unlocks_dialogue"]
          return unless (exit = branch["unlocks_exit"])

          state.unlock_exit(exit["room"] || room_id, exit["direction"])
        end

        def should_consume?(roll_spec, succeeded)
          consume_on = roll_spec["consume_on"]
          return false unless consume_on

          consume_on == "any" ||
            (consume_on == "failure" && !succeeded) ||
            (consume_on == "success" && succeeded)
        end
    end
  end
end
