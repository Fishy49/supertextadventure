# frozen_string_literal: true

module ClassicGame
  class Engine
    # Talking to the game rather than to the world: no turn passes.
    FREE_VERBS = %i[unknown help save quit restart].freeze

    class << self
      # Plays one command and returns the answer with the new state in it. The
      # given state is left alone, so a command that fails changes nothing.
      # A restart starts over in latest_world, if there is a newer one.
      def execute(state:, player_id:, command_text:, latest_world: state.world)
        new_state = state.copy
        play(state: new_state, player_id: player_id, command_text: command_text, latest_world: latest_world)
          .merge(state: new_state)
      rescue StandardError => e
        Rails.logger.error("ClassicGame::Engine error: #{e.message}")
        Rails.logger.error(e.backtrace.join("\n"))
        error_response("Something went wrong: #{e.message}").merge(state: state)
      end

      private

        def play(state:, player_id:, command_text:, latest_world:)
          ps = state.player_state(player_id)
          return handle_restart_confirmation(state, player_id, command_text, latest_world) if ps["confirming_restart"]

          command = CommandParser.parse(command_text)

          # A dead player can only restart (pending_restart on the player means dead)
          if ps["pending_restart"] && command[:verb] != :restart
            return error_response("You are dead. Type RESTART to try again.")
          end

          # Check if a dice roll is pending - route all input to RollHandler
          if ps["pending_roll"] && !ps["pending_restart"]
            result = Handlers::RollHandler.new(state: state, player_id: player_id).handle(command)
            return process_npc_movement(state, player_id, result)
          end

          return saved_response if %i[save quit].include?(command[:verb])

          # Route to appropriate handler
          handler = get_handler(command[:verb], state: state, player_id: player_id)

          return unknown_command_response(command) unless handler

          result = handler.handle(command)
          return result if FREE_VERBS.include?(command[:verb])

          # Check for aggressive creatures after the player acts. Fleeing buys
          # one free turn, or the same creature would attack again at once.
          result = check_aggressive_creatures(state, player_id, command, result) unless command[:verb] == :flee
          process_npc_movement(state, player_id, result)
        end

        def process_npc_movement(state, player_id, result)
          messages = NpcMovementProcessor.process(state: state, player_id: player_id)
          return result if messages.empty?

          combined = result[:response]
          messages.each { |msg| combined += "\n\n#{msg}" }
          result.merge(response: combined)
        end

        def check_aggressive_creatures(state, player_id, command, result)
          ps = state.player_state(player_id)
          return result if ps.dig("combat", "active")
          # A defeated player is waiting to restart; nothing attacks a corpse.
          return result if ps["pending_restart"]

          # Increment room action counter
          ps["room_actions"] ||= {}
          room_id = ps["current_room"]
          ps["room_actions"][room_id] = (ps["room_actions"][room_id] || 0) + 1
          state.update_player_state(player_id, ps)

          room_state = state.room_state(room_id)
          creatures = room_state["creatures"] || []
          world = state.world

          creatures.each do |creature_id|
            creature_def = world.dig("creatures", creature_id)
            next unless creature_def
            next unless creature_def["hostile"]
            next if should_defer_attack?(creature_def, ps, room_id, command, creature_id)

            # Creature attacks - build attack via InteractHandler
            attack_command = { verb: :attack, target: creature_id, modifier: nil, raw: "attack #{creature_id}" }
            handler = Handlers::InteractHandler.new(state: state, player_id: player_id)
            attack_result = handler.handle(attack_command)

            aggro_text = creature_def["aggro_text"] || "The #{creature_def['name']} attacks you!"
            combined = "#{result[:response]}\n\n#{aggro_text}\n\n#{attack_result[:response]}"
            return result.merge(
              response: combined
            )
          end

          result
        end

        def should_defer_attack?(creature_def, player_state, room_id, command, creature_id)
          condition = creature_def["attack_condition"]

          # No condition = attack immediately on any action
          return false unless condition

          if condition["moves"]
            actions = player_state.dig("room_actions", room_id) || 0
            return actions < condition["moves"]
          end

          if condition["room_entries"]
            entries = player_state.dig("room_entries", room_id) || 0
            return entries < condition["room_entries"]
          end

          if condition["on_talk"]
            return !(command[:verb] == :talk && talk_targets_creature?(command, creature_id, creature_def))
          end

          # Unknown condition type - don't attack
          true
        end

        def talk_targets_creature?(command, creature_id, creature_def)
          # "talk to X" puts X in the modifier, "ask X about Y" in the target
          typed = command[:target].presence || command[:modifier]
          typed == creature_id || Naming.called?(creature_def, typed)
        end

        def get_handler(verb, state:, player_id:)
          # PRIORITY: Route to CombatHandler if in combat
          player_state = state.player_state(player_id)
          return Handlers::CombatHandler.new(state: state, player_id: player_id) if player_state.dig("combat", "active")

          handler_class = case verb
                          when :go, :enter, :leave, :climb
                            Handlers::MovementHandler
                          when :look, :examine, :inventory
                            Handlers::ExamineHandler
                          when :take, :drop, :use
                            Handlers::ItemHandler
                          when :open, :close, :put
                            Handlers::ContainerHandler
                          when :talk, :attack, :give
                            Handlers::InteractHandler
                          when :roll
                            Handlers::RollHandler
                          when :restart
                            Handlers::RestartHandler
                          when :defend, :flee
                            # These should only be available in combat, but just in case
                            nil
                          when :help
                            return help_handler
                          end

          handler_class&.new(state: state, player_id: player_id)
        end

        def handle_restart_confirmation(state, player_id, command_text, latest_world)
          response_text = command_text.strip.downcase

          if %w[yes y].include?(response_text)
            state.restart(latest_world)

            {
              success: true,
              response: "=== GAME RESTARTED ===\n\n#{StartingRoom.describe(state)}",
              restarted: true
            }
          elsif %w[no n].include?(response_text)
            # Cancel the restart
            state.update_player_state(player_id, state.player_state(player_id).except("confirming_restart"))

            {
              success: true,
              response: "Restart cancelled. The game continues..."
            }
          else
            # Invalid response, ask again
            {
              success: false,
              response: "Please answer YES or NO."
            }
          end
        end

        def saved_response
          {
            success: true,
            response: "Your game is saved after every command, so you can stop any time."
          }
        end

        def help_handler
          # Simple static help handler that doesn't need game state
          Class.new do
            def handle(_command)
              {
                success: true,
                response: <<~HELP
                  Available commands:

                  MOVEMENT: GO/MOVE [direction or exit], N/S/E/W, ENTER, LEAVE, CLIMB
                  OBSERVE: LOOK, EXAMINE [object], INVENTORY/I
                  ITEMS: TAKE/GET [item], TAKE ALL, DROP [item], USE [item] ON [target]
                  CONTAINERS: OPEN [container], CLOSE [container], PUT [item] IN [container]
                  INTERACT: TALK TO [npc], ATTACK [creature], GIVE [item] TO [npc]
                  COMBAT: ATTACK, DEFEND, FLEE, USE [item] (while in combat)
                  GAME: RESTART (reset game to beginning)

                  Directions: NORTH/N, SOUTH/S, EAST/E, WEST/W, UP/U, DOWN/D, NE, NW, SE, SW

                  Tips: You can use shortcuts (N instead of NORTH, I instead of INVENTORY)
                HELP
              }
            end
          end.new
        end

        def unknown_command_response(command)
          {
            success: false,
            response: "I don't understand '#{command[:raw]}'. Type HELP for available commands."
          }
        end

        def error_response(message)
          {
            success: false,
            response: message
          }
        end
    end
  end
end
