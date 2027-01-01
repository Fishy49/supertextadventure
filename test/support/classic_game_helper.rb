# frozen_string_literal: true

# Helpers for testing ClassicGame handlers without hitting the database.
module ClassicGameTestHelper
  FakeUser = Struct.new(:id)

  # ─── Engine helper ─────────────────────────────────────────────────────────

  # Route a command through the full Engine and carry the new state over into
  # game. The user can be anything that responds to #id.
  def execute_engine(game, user, command_text)
    result = ClassicGame::Engine.execute(state: game, player_id: user.id, command_text: command_text)
    game.data.replace(result[:state].data)
    result.merge(told(result[:events], user.id))
  end

  # What a player reads of these events, and whether the command was carried out.
  def told(events, player_id = 1)
    { response: ClassicGame::Narrator.story(events, player_id), success: events.none? { |event| event["type"] == "refused" } }
  end

  # Type several commands as player 1 and return the last answer.
  def play(game, *commands)
    commands.map { |text| execute_engine(game, FakeUser.new(1), text)[:response] }.last
  end

  # ─── Builders ──────────────────────────────────────────────────────────────

  def build_world(rooms: {}, items: {}, npcs: {}, creatures: {}, starting_room: nil)
    {
      "meta" => { "starting_room" => starting_room || rooms.keys.first&.to_s },
      "rooms" => rooms,
      "items" => items,
      "npcs" => npcs,
      "creatures" => creatures
    }
  end

  # Returns a state pre-populated with optional player/room state overrides.
  def build_game(world_data:, player_id: 1, player_state: nil, room_states: {}, seed: 42)
    game = ClassicGame::State.start(world_data, seed: seed)
    put_player(game, player_state, id: player_id) if player_state
    game.data["room_states"].merge!(room_states)
    game
  end

  def put_player(game, player_state, id: 1)
    game.data["player_states"][id.to_s] = player_state
  end

  # Shorthand to build a player_state hash for use in build_game.
  def player_state_in(room_id, inventory: [], health: 10, max_health: 10, fighting: nil)
    {
      "current_room" => room_id.to_s,
      "inventory" => inventory,
      "health" => health,
      "max_health" => max_health,
      "visited_rooms" => [],
      "fighting" => fighting
    }.compact
  end
end
