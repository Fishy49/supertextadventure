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

    def play(text, latest_world)
      status = state.status(player_id)
      return confirm_restart(text, latest_world) if status == "confirming"

      command = CommandParser.parse(text)
      handler = handler_for(status, command[:verb])
      return talk_about_the_game(command) unless handler

      # Nobody attacks right after an escape, or while the player rolls dice
      truce = command[:verb] == :flee || player["pending_roll"]
      events = handler.new(state: state, player_id: player_id).handle(command)
      return events if FREE_VERBS.include?(command[:verb])

      events += creatures_attack(command) unless truce
      events += NpcMovementProcessor.process(state: state, player_id: player_id)
      events.reject { |event| event["seen_by"].empty? }
    end

    private

      def handler_for(status, verb)
        return if status == "dead"
        return Handlers::RollHandler if status == "rolling"
        return if %i[save quit].include?(verb)
        return Handlers::CombatHandler if status == "fighting"

        HANDLERS.find { |_, verbs| verbs.include?(verb) }&.first
      end

      def talk_about_the_game(command)
        return ask_restart if command[:verb] == :restart
        return refuse(:dead) if state.dead?(player_id)

        case command[:verb]
        when :save, :quit then [event("saved")]
        when :help then [event("help")]
        else refuse(:not_understood, typed: command[:raw])
        end
      end

      # One creature at a time, the first that has a reason to
      def creatures_attack(command)
        return [] if player["fighting"] || state.dead?(player_id)

        actions = (player["room_actions"] ||= {})
        actions[room_id] = (actions[room_id] || 0) + 1
        id = here["creatures"].find { |creature_id| attacks?(creature_id, command) }
        return [] unless id

        fight = Handlers::CombatHandler.new(state: state, player_id: player_id).handle({ verb: :attack, target: id })
        [event("provoked", creature: state.thing("creatures", id), text: world.dig("creatures", id, "aggro_text")),
         *fight]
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
        [event("restart_asked")]
      end

      def confirm_restart(text, latest_world)
        case text.strip.downcase
        when "yes", "y"
          state.restart(latest_world)
          [Engine.opening(state, again: true)]
        when "no", "n"
          player.delete("confirming_restart")
          [event("restart_cancelled")]
        else
          refuse(:yes_or_no)
        end
      end
  end
end
