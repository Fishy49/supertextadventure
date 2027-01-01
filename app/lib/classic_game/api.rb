# frozen_string_literal: true

module ClassicGame
  # All that any client needs, in four calls. What goes in and every answer is
  # plain JSON. Whoever keeps the state gets the new one to save, and everything
  # that happened, next to the answer.
  module Api
    module_function

    # What this player sees and can do
    def view(state, player_id)
      View.of(state, player_id)
    end

    # One command. The answer has what this player may know of it, and the new view.
    def act(state, player_id, command, latest_world: state.world)
      result = Engine.execute(state: state, player_id: player_id, command_text: command, latest_world: latest_world)
      seen = result[:events].select { |event| Event.seen_by?(event, player_id) }
      result.merge(answer: { "events" => seen, "view" => view(result[:state], player_id) })
    end

    # A game master's change, or the reason why not. See Proposal for the changes.
    def propose(state, change)
      result = Proposal.new(state, change).result
      result.merge(answer: { "events" => result[:events] })
    end

    # Is this world sound, and can it be won?
    def check(world, **limits)
      linter = WorldLinter.new(world)
      valid = linter.errors.empty?
      { "valid" => valid, "problems" => linter.problems.map { |problem| problem.except(:target).stringify_keys },
        "goal" => (Search.new(State.start(linter.world, seed: 0), **limits).report if valid) }.compact
    end
  end
end
