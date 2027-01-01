# frozen_string_literal: true

module ClassicGame
  # Decides whose turn it is. The player acts, then a hostile creature in the
  # room may attack, then those who patrol move on.
  class Turn < BaseHandler
    HANDLERS = {
      Handlers::MovementHandler => %i[go enter leave climb],
      Handlers::ExamineHandler => %i[look examine inventory],
      Handlers::ItemHandler => %i[take drop use],
      Handlers::ContainerHandler => %i[open close put],
      Handlers::InteractHandler => %i[talk give],
      Handlers::CombatHandler => %i[attack],
      Handlers::RollHandler => %i[roll]
    }.freeze

    # Talking to the game rather than to the world: no turn passes.
    FREE_VERBS = %i[unknown help save quit restart].freeze

    HELP = <<~HELP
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

    def play(text, latest_world)
      return confirm_restart(text, latest_world) if player["confirming_restart"]

      command = CommandParser.parse(text)
      handler = handler_for(command[:verb])
      return talk_about_the_game(command) unless handler

      # Nobody attacks right after an escape, or while the player rolls dice
      truce = command[:verb] == :flee || player["pending_roll"]
      result = handler.new(state: state, player_id: player_id).handle(command)
      return result if FREE_VERBS.include?(command[:verb])

      story = [result[:response]]
      story.concat(creatures_attack(command)) unless truce
      story.concat(NpcMovementProcessor.process(state: state, player_id: player_id))
      result.merge(response: story.join("\n\n"))
    end

    private

      def handler_for(verb)
        return if state.dead?(player_id)
        return Handlers::RollHandler if player["pending_roll"]
        return if %i[save quit].include?(verb)
        return Handlers::CombatHandler if player["fighting"]

        HANDLERS.find { |_, verbs| verbs.include?(verb) }&.first
      end

      def talk_about_the_game(command)
        return ask_restart if command[:verb] == :restart
        return failure("You are dead. Type RESTART to try again.") if state.dead?(player_id)

        case command[:verb]
        when :save, :quit then success("Your game is saved after every command, so you can stop any time.")
        when :help then success(HELP)
        else failure("I don't understand '#{command[:raw]}'. Type HELP for available commands.")
        end
      end

      # One creature at a time, the first that has a reason to
      def creatures_attack(command)
        return [] if player["fighting"] || state.dead?(player_id)

        actions = (player["room_actions"] ||= {})
        actions[room_id] = (actions[room_id] || 0) + 1
        id = here["creatures"].find { |creature_id| attacks?(creature_id, command) }
        return [] unless id

        creature = world.dig("creatures", id)
        fight = Handlers::CombatHandler.new(state: state, player_id: player_id).handle({ verb: :attack, target: id })
        [creature["aggro_text"] || "The #{creature['name']} attacks you!", fight[:response]]
      end

      def attacks?(creature_id, command)
        creature = world.dig("creatures", creature_id)
        return false unless creature && creature["hostile"]

        condition = creature["attack_condition"]
        return true unless condition
        return player["room_actions"][room_id] >= condition["moves"] if condition["moves"]
        return (player.dig("room_entries", room_id) || 0) >= condition["room_entries"] if condition["room_entries"]

        condition["on_talk"] && command[:verb] == :talk &&
          Naming.find({ creature_id => creature }, command[:target].presence || command[:modifier]).present?
      end

      # The question is for the one who asked, so nobody else can confirm it
      def ask_restart
        player["confirming_restart"] = true
        success("Restart the game for everyone? All progress will be lost! Continue? (YES/NO)")
      end

      def confirm_restart(text, latest_world)
        case text.strip.downcase
        when "yes", "y"
          state.restart(latest_world)
          success("=== GAME RESTARTED ===\n\n#{RoomText.opening(state)}").merge(restarted: true)
        when "no", "n"
          player.delete("confirming_restart")
          success("Restart cancelled. The game continues...")
        else
          failure("Please answer YES or NO.")
        end
      end
  end
end
