# frozen_string_literal: true

# Each fighter had a copy of the creature's health. Now the creature has one,
# and a player only says whom they are fighting. The most worn copy counts.
class ShareCreatureHealthInGameState < ActiveRecord::Migration[8.1]
  class Game < ActiveRecord::Base; end

  def up
    each_state do |state|
      healths = state["creature_health"] ||= {}
      state["player_states"].each_value do |player|
        fight = player.delete("combat")
        player.delete("pending_restart") # the dead have no health, which says it all
        next unless fight

        id = player["fighting"] = fight["creature_id"]
        healths[id] = [healths[id], fight["creature_health"]].compact.min
      end
    end
  end

  def down
    each_state do |state|
      healths = state.delete("creature_health") || {}
      state["player_states"].each_value do |player|
        player["pending_restart"] = true if player["health"]&.zero?
        next unless (id = player.delete("fighting"))

        full = state.dig("world_snapshot", "creatures", id, "health")
        player["combat"] = { "active" => true, "creature_id" => id, "creature_health" => healths[id] || full,
                             "creature_max_health" => full, "round_number" => 1, "defending" => false }
      end
    end
  end

  private

    def each_state
      Game.where(game_type: "classic").where.not(game_state: {}).find_each do |game|
        yield game.game_state
        game.update_columns(game_state: game.game_state) # rubocop:disable Rails/SkipsModelValidations
      end
    end
end
