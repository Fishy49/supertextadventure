# frozen_string_literal: true

# The worlds the app ships. Seeding again replaces them with what the files say.
Rails.root.glob("games/*.json").each do |file|
  data = JSON.parse(file.read)
  World.find_or_initialize_by(name: data["meta"]["name"])
       .update!(description: data["meta"]["description"], world_data: data)
end

load Rails.root.join("db/seeds/sample_dungeon.rb")

# Used by /dev/game
load Rails.root.join("db/seeds/feature_test_world.rb")
