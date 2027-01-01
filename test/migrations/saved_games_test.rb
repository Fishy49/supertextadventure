# frozen_string_literal: true

require "test_helper"
require Rails.root.join("db/migrate/20270101000004_put_seed_and_starting_hp_in_game_state")
require Rails.root.join("db/migrate/20270101000005_share_creature_health_in_game_state")

# Games saved before the engine moved out of the Game model still load.
class SavedGamesTest < ActiveSupport::TestCase
  include ClassicGameTestHelper

  setup do
    @game = Game.create!(name: "Old save", game_type: "classic", host: users(:player1), world: worlds(:qa_test_world),
                         starting_hp: 30)
  end

  test "an old save gets a seed, its starting health and its containers' contents" do
    world = { "meta" => { "starting_room" => "hall" }, "rooms" => { "hall" => { "name" => "Hall", "items" => ["chest"] } },
              "items" => { "gold" => { "name" => "Gold" }, "gem" => { "name" => "Gem" },
                           "chest" => { "name" => "Chest", "is_container" => true, "contents" => %w[gold gem] } } }
    old = { "world_snapshot" => world, "player_states" => {}, "room_states" => {}, "turn_count" => 4,
            "container_states" => { "chest" => { "open" => true, "removed_items" => ["gold"] } } }
    @game.update!(game_state: old)

    migrate PutSeedAndStartingHpInGameState, :up

    state = @game.state
    assert_equal 30, state.player_state(1)["health"]
    assert_equal ["gem"], state.contents("chest")
    assert_includes play(state, "take gem"), "You take the Gem"
    assert_includes 0...(2**53), state.data["seed"]

    migrate PutSeedAndStartingHpInGameState, :down
    assert_empty @game.game_state.keys & %w[seed starting_hp]
  end

  test "a fight saved halfway goes on, with one health for the creature" do
    state = @game.state.data
    spider = state.dig("world_snapshot", "creatures", "cave_spider")
    fight = { "active" => true, "creature_id" => "cave_spider", "creature_max_health" => spider["health"], "round_number" => 3 }
    state["player_states"] = {
      "1" => player_state_in("cave").merge("combat" => fight.merge("creature_health" => 4)),
      "2" => player_state_in("cave").merge("combat" => fight.merge("creature_health" => 2)),
      "3" => player_state_in("cave").merge("combat" => nil)
    }
    @game.update!(game_state: state.except("creature_health"))

    migrate ShareCreatureHealthInGameState, :up

    assert_equal(["cave_spider", "cave_spider", nil], [1, 2, 3].map { |id| @game.state.player_state(id)["fighting"] })
    assert_equal 2, @game.state.creature_health("cave_spider")
    assert_match(/You strike the|drops/, play(@game.state, "attack"))

    migrate ShareCreatureHealthInGameState, :down
    players = @game.game_state["player_states"]
    assert_equal({ "active" => true, "creature_id" => "cave_spider", "creature_health" => 2, "round_number" => 1,
                   "creature_max_health" => spider["health"], "defending" => false }, players["2"]["combat"])
    assert_not players["3"].key?("fighting")
  end

  private

    def migrate(migration, direction)
      ActiveRecord::Migration.suppress_messages { migration.new.public_send(direction) }
      @game.reload
    end
end
