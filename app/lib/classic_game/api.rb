# frozen_string_literal: true

module ClassicGame
  # What any client needs, as JSON in and JSON out. Nothing is saved here.
  module Api
    module_function

    # Is this world sound, and can it be won?
    def check(world, **limits)
      linter = WorldLinter.new(world)
      valid = linter.errors.empty?
      { "valid" => valid, "problems" => linter.problems.map { |problem| problem.except(:target).stringify_keys },
        "goal" => (Search.new(State.start(linter.world, seed: 0), **limits).report if valid) }.compact
    end
  end
end
