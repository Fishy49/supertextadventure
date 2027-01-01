# frozen_string_literal: true

module ClassicGame
  # Plays a world through the real engine with no database: one player, one
  # state in memory. Every command is recorded in #transcript and #state
  # summarizes where things stand, so a script (or an agent) can check that a
  # puzzle actually works.
  #
  #   play = ClassicGame::Playthrough.new(world_data, seed: 7)
  #   play.intro          # => "=== Cellar ===\n..."
  #   play.run("take key") # => #<Turn command="take key" response="Taken." success=true>
  #   play.state          # => { "room" => "cellar", "inventory" => ["key"], ... }
  class Playthrough
    PLAYER = 1
    Turn = Struct.new(:command, :response, :success, keyword_init: true)

    attr_reader :transcript, :seed

    # seed makes dice rolls, flee attempts, and damage variance repeatable.
    def initialize(world_data, seed: nil)
      world = world_data.is_a?(String) ? JSON.parse(world_data) : world_data
      @seed = seed
      @game = State.start(world.deep_stringify_keys, seed: seed || Random.rand(2**53))
      @transcript = []
    end

    def intro
      Narrator.story([Engine.opening(@game)], PLAYER)
    end

    def run(command_text)
      result = Engine.execute(state: @game, player_id: PLAYER, command_text: command_text.to_s)
      @game = result[:state]
      turn = Turn.new(command: command_text, response: Narrator.story(result[:events], PLAYER),
                      success: result[:events].none? { |event| event["type"] == "refused" })
      transcript << turn
      turn
    end

    def player_state
      @game.player_state(PLAYER)
    end

    def last_response
      transcript.last&.response.to_s
    end

    def state
      ps = player_state
      {
        "room" => ps["current_room"],
        "inventory" => Array(ps["inventory"]),
        "health" => ps["health"],
        "max_health" => ps["max_health"],
        "flags" => @game.data["global_flags"],
        "turns" => @game.turn_count,
        "visited" => Array(ps["visited_rooms"]),
        "in_combat" => ps["fighting"].present?,
        "pending_roll" => ps["pending_roll"].present?,
        "dead" => @game.dead?(PLAYER)
      }
    end
  end
end
