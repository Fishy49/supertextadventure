# frozen_string_literal: true

# The engine reads only game_state now, so a saved game needs its own seed and
# starting health in there. Containers list what is in them, not what was taken.
class PutSeedAndStartingHpInGameState < ActiveRecord::Migration[8.1]
  class Game < ActiveRecord::Base; end

  def up
    each_state do |game, state|
      state["seed"] ||= Random.rand(2**53)
      state["starting_hp"] ||= game.starting_hp || 10
      (state["container_states"] || {}).each do |id, container|
        taken = container.delete("removed_items")
        container["contents"] ||= (state.dig("world_snapshot", "items", id, "contents") || []) - taken if taken
      end
    end
  end

  # The older code reads "contents" too, so only the new keys go.
  def down
    each_state { |_, state| state.except!("seed", "starting_hp") }
  end

  private

    def each_state
      Game.where(game_type: "classic").where.not(game_state: {}).find_each do |game|
        yield game, game.game_state
        game.update_columns(game_state: game.game_state) # rubocop:disable Rails/SkipsModelValidations
      end
    end
end
