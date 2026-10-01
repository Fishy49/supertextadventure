# frozen_string_literal: true

require "test_helper"

class GameTest < ActiveSupport::TestCase
  test "classic games are numbered per player per world and seat their creator" do
    world = worlds(:qa_test_world)
    player = users(:player1)

    first = Game.create!(created_by: player.id, game_type: :classic, world: world, max_players: 1)
    second = Game.create!(created_by: player.id, game_type: :classic, world: world, max_players: 1)

    assert_equal "Game 1", first.name
    assert_equal "Game 2", second.name
    assert first.solo?
    assert_equal player.username, first.game_user(player).character_name
  end

  test "a named classic game keeps its name" do
    game = Game.create!(created_by: users(:player1).id, game_type: :classic, world: worlds(:qa_test_world),
                        name: "Spelunking", max_players: 3)
    assert_equal "Spelunking", game.name
    assert_not game.solo?
  end

  test "one host cannot reuse a name in the same place, but another host can" do
    Game.create!(created_by: users(:owner).id, game_type: :chat, name: "Dupe", max_players: 4)

    same_host = Game.new(created_by: users(:owner).id, game_type: :chat, name: "dupe", max_players: 4)
    assert_not same_host.valid?

    other_host = Game.new(created_by: users(:player1).id, game_type: :chat, name: "Dupe", max_players: 4)
    assert other_host.valid?
  end

  test "joinable games are listed, open, not full, and not yours" do
    joinable = Game.joinable_by_user(users(:player1))

    assert_includes joinable, games(:one), "an open, listed table"
    assert_includes joinable, games(:classic_open), "an open, listed game with a free seat"
    assert_not_includes joinable, games(:two), "closed to newcomers"
    assert_empty Game.joinable_by_user(users(:owner)), "your own games are not joinable"
  end

  test "a classic game refuses a world the engine cannot run, and leaves nothing behind" do
    game = Game.new(created_by: users(:player1).id, game_type: :classic, world: worlds(:one), max_players: 1)

    assert_no_difference "Game.count" do
      assert_not game.save
    end
    assert_match(/needs fixing in the builder/, game.errors.full_messages.join)
  end

  test "seats cannot exceed the limit" do
    game = Game.new(created_by: users(:owner).id, game_type: :chat, name: "Crowd", max_players: Game::SEAT_LIMIT + 1)
    assert_not game.valid?
  end
end
