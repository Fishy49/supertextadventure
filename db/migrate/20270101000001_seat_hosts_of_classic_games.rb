# frozen_string_literal: true

# Classic games made before hosts were seated have a creator who cannot play.
class SeatHostsOfClassicGames < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      INSERT INTO game_users (game_id, user_id, character_name, current_health, max_health, created_at, updated_at)
      SELECT games.id, users.id, users.username, games.starting_hp, games.starting_hp, now(), now()
      FROM games JOIN users ON users.id = games.created_by
      WHERE games.game_type = 'classic'
      ON CONFLICT (game_id, user_id) DO NOTHING
    SQL
  end

  # A seat added here looks like any other, so rolling back leaves them.
  def down; end
end
