# frozen_string_literal: true

# Creates a World record for each file in games/ whose name is not in the
# database yet.
class GameWorldSync
  def self.run(games_dir = Rails.root.join("games"))
    games_dir.glob("*.json").each do |file|
      data = JSON.parse(file.read)
      name = data.dig("meta", "name")

      unless name
        Rails.logger.warn("game_world_sync: Skipping #{file.basename} - missing meta.name")
        next
      end

      World.find_or_create_by!(name: name) do |world|
        world.description = data.dig("meta", "description") || ""
        world.world_data = data
        Rails.logger.info("game_world_sync: Created world '#{name}' from #{file.basename}")
      end
    rescue StandardError => e # one bad file must never stop the app from booting
      Rails.logger.warn("game_world_sync: Skipping #{file.basename} - #{e.message}")
    end
  end
end
