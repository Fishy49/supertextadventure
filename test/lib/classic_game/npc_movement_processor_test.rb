# frozen_string_literal: true

require "test_helper"

class NpcMovementProcessorTest < ActiveSupport::TestCase
  include ClassicGameTestHelper

  USER_ID = 1

  # ─── Patrol tests ───────────────────────────────────────────────────────────

  test "patrol NPC moves to next room after duration expires" do
    world = build_world(
      starting_room: "room_a",
      rooms: {
        "room_a" => { "name" => "Room A", "description" => "Room A.", "npcs" => ["guard"], "exits" => { "east" => "room_b" } },
        "room_b" => { "name" => "Room B", "description" => "Room B.", "exits" => { "west" => "room_a" } }
      },
      npcs: {
        "guard" => {
          "name" => "Guard",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "room_a", "duration" => 2 },
              { "room" => "room_b", "duration" => 2 }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("room_a"))

    3.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_not_includes game.room_state("room_a")["npcs"], "guard"
    assert_includes game.room_state("room_b")["npcs"], "guard"
  end

  test "a patrol stop without a duration lasts one turn" do
    world = build_world(
      rooms: { "hall" => { "name" => "Hall", "description" => "Long.", "npcs" => ["guard"], "exits" => {} },
               "yard" => { "name" => "Yard", "description" => "Open.", "exits" => {} } },
      npcs: { "guard" => { "name" => "Guard",
                           "movement" => { "type" => "patrol", "schedule" => [{ "room" => "hall" }, { "room" => "yard" }] } } }
    )
    game = build_game(world_data: world)

    replies = Array.new(3) { execute_engine(game, FakeUser.new(USER_ID), "look")[:response] }

    assert_no_match(/leaves/, replies[0])
    assert_match(/The Guard leaves/, replies[1])
    assert_match(/The Guard arrives/, replies[2])
  end

  test "a patrol placed in no room starts at its first stop, and stays dead once killed" do
    patrol = { "type" => "patrol", "schedule" => [{ "room" => "hall", "duration" => 1 }, { "room" => "yard", "duration" => 1 }] }
    world = build_world(
      rooms: { "hall" => { "name" => "Hall", "description" => "Long.", "exits" => {} },
               "yard" => { "name" => "Yard", "description" => "Open.", "exits" => {} } },
      npcs: { "cook" => { "name" => "Cook", "movement" => patrol } },
      creatures: { "rat" => { "name" => "Rat", "health" => 1, "attack" => 1, "movement" => patrol } }
    )
    game = build_game(world_data: world)

    assert_match(/Present: Cook\n\nCreatures: Rat/, told([ClassicGame::Engine.opening(game)])[:response])
    play game, "attack rat", "attack"
    replies = Array.new(6) { play(game, "look") }
    assert_match(/The Cook leaves/, replies.join)
    assert_match(/The Cook arrives/, replies.join)
    assert_no_match(/Rat/, replies.join)
  end

  test "a triggered character placed in no room arrives when the flag is set" do
    arrival = { "type" => "triggered", "trigger_flag" => "bell", "destination" => "hall" }
    world = build_world(rooms: { "hall" => { "name" => "Hall", "description" => "Long.", "exits" => {} } },
                        npcs: { "cook" => { "name" => "Cook", "movement" => arrival } })
    game = build_game(world_data: world)

    assert_no_match(/Cook/, play(game, "look"))
    game.set_flag("bell", true)
    assert_match(/The Cook arrives/, play(game, "look"))
    assert_match(/Present: Cook/, play(game, "look"))
  end

  test "patrol NPC cycles back to first room" do
    world = build_world(
      starting_room: "room_a",
      rooms: {
        "room_a" => { "name" => "Room A", "description" => "Room A.", "npcs" => ["guard"], "exits" => { "east" => "room_b" } },
        "room_b" => { "name" => "Room B", "description" => "Room B.", "exits" => { "west" => "room_a" } }
      },
      npcs: {
        "guard" => {
          "name" => "Guard",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "room_a", "duration" => 2 },
              { "room" => "room_b", "duration" => 2 }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("room_c"))

    5.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_includes game.room_state("room_a")["npcs"], "guard"
    assert_not_includes game.room_state("room_b")["npcs"], "guard"
  end

  test "patrol NPC stays put when next step is blocked by player proximity" do
    world = build_world(
      starting_room: "tavern",
      rooms: {
        "tavern" => { "name" => "Tavern", "description" => "Tavern.", "npcs" => ["barkeep"], "exits" => { "east" => "storage" } },
        "storage" => { "name" => "Storage", "description" => "Storage.", "exits" => { "west" => "tavern" } },
        "other_room" => { "name" => "Other", "description" => "Other.", "exits" => {} }
      },
      npcs: {
        "barkeep" => {
          "name" => "Barkeep",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "tavern", "duration" => 2 },
              { "room" => "storage", "duration" => 2, "blocked_while_player_in" => ["tavern"] }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("tavern"))

    3.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_includes game.room_state("tavern")["npcs"], "barkeep"
    assert_not_includes game.room_state("storage")["npcs"] || [], "barkeep"
  end

  test "patrol NPC moves once player leaves the blocking room" do
    world = build_world(
      starting_room: "tavern",
      rooms: {
        "tavern" => { "name" => "Tavern", "description" => "Tavern.", "npcs" => ["barkeep"], "exits" => { "east" => "storage" } },
        "storage" => { "name" => "Storage", "description" => "Storage.", "exits" => { "west" => "tavern" } },
        "other_room" => { "name" => "Other", "description" => "Other.", "exits" => {} }
      },
      npcs: {
        "barkeep" => {
          "name" => "Barkeep",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "tavern", "duration" => 2 },
              { "room" => "storage", "duration" => 2, "blocked_while_player_in" => ["tavern"] }
            ]
          }
        }
      }
    )
    ps = player_state_in("tavern")
    game = build_game(world_data: world, player_id: USER_ID, player_state: ps)

    3.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_includes game.room_state("tavern")["npcs"], "barkeep"

    # Move player out of tavern
    ps["current_room"] = "other_room"
    put_player(game, ps)

    ClassicGame::NpcMovementProcessor.process(game)

    assert_includes game.room_state("storage")["npcs"], "barkeep"
    assert_not_includes game.room_state("tavern")["npcs"], "barkeep"
  end

  test "a patrol waits for every player, not only the one whose turn it is" do
    rooms = %w[tavern storage garden].index_with { |id| { "name" => id.capitalize, "description" => "#{id}." } }
    stops = [{ "room" => "tavern" }, { "room" => "storage", "blocked_while_player_in" => ["tavern"] }]
    world = build_world(starting_room: "garden", rooms: rooms,
                        npcs: { "barkeep" => { "name" => "Barkeep",
                                               "movement" => { "type" => "patrol", "schedule" => stops } } })
    game = build_game(world_data: world, player_id: USER_ID, player_state: player_state_in("garden"))
    game.player_state(2)["current_room"] = "tavern"

    4.times { ClassicGame::NpcMovementProcessor.process(game) }
    assert_equal ["barkeep"], game.room_state("tavern")["npcs"]

    game.player_state(2)["current_room"] = "garden"
    ClassicGame::NpcMovementProcessor.process(game)
    assert_equal ["barkeep"], game.room_state("storage")["npcs"]
  end

  # ─── Triggered movement tests ───────────────────────────────────────────────

  test "triggered movement fires when flag is set" do
    world = build_world(
      starting_room: "hall",
      rooms: {
        "cave" => { "name" => "Cave", "description" => "Cave.", "creatures" => ["bat"], "exits" => { "east" => "hall" } },
        "hall" => { "name" => "Hall", "description" => "Hall.", "exits" => { "west" => "cave" } }
      },
      creatures: {
        "bat" => {
          "name" => "Bat",
          "movement" => {
            "type" => "triggered",
            "trigger_flag" => "alarm",
            "destination" => "hall"
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("hall"))
    game.set_flag("alarm", true)

    ClassicGame::NpcMovementProcessor.process(game)

    assert_not_includes game.room_state("cave")["creatures"], "bat"
    assert_includes game.room_state("hall")["creatures"], "bat"
  end

  test "triggered movement only fires once" do
    world = build_world(
      starting_room: "hall",
      rooms: {
        "cave" => { "name" => "Cave", "description" => "Cave.", "creatures" => ["bat"], "exits" => { "east" => "hall" } },
        "hall" => { "name" => "Hall", "description" => "Hall.", "exits" => { "west" => "cave" } }
      },
      creatures: {
        "bat" => {
          "name" => "Bat",
          "movement" => {
            "type" => "triggered",
            "trigger_flag" => "alarm",
            "destination" => "hall"
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("hall"))
    game.set_flag("alarm", true)

    2.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_includes game.room_state("hall")["creatures"], "bat"
    assert_not_includes game.room_state("cave")["creatures"] || [], "bat"
  end

  test "triggered movement does not fire when flag is not set" do
    world = build_world(
      starting_room: "hall",
      rooms: {
        "cave" => { "name" => "Cave", "description" => "Cave.", "creatures" => ["bat"], "exits" => { "east" => "hall" } },
        "hall" => { "name" => "Hall", "description" => "Hall.", "exits" => { "west" => "cave" } }
      },
      creatures: {
        "bat" => {
          "name" => "Bat",
          "movement" => {
            "type" => "triggered",
            "trigger_flag" => "alarm",
            "destination" => "hall"
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("hall"))

    ClassicGame::NpcMovementProcessor.process(game)

    assert_includes game.room_state("cave")["creatures"], "bat"
    assert_not_includes game.room_state("hall")["creatures"] || [], "bat"
  end

  # ─── Message generation tests ────────────────────────────────────────────────

  test "departure message shown when NPC leaves player room" do
    world = build_world(
      starting_room: "tavern",
      rooms: {
        "tavern" => { "name" => "Tavern", "description" => "Tavern.", "npcs" => ["barkeep"], "exits" => { "east" => "storage" } },
        "storage" => { "name" => "Storage", "description" => "Storage.", "exits" => { "west" => "tavern" } }
      },
      npcs: {
        "barkeep" => {
          "name" => "Barkeep",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "tavern", "duration" => 2 },
              { "room" => "storage", "duration" => 2 }
            ],
            "depart_msg" => "The Barkeep heads to the back."
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("tavern"))

    messages = []
    3.times { messages = told(ClassicGame::NpcMovementProcessor.process(game), USER_ID)[:response] }

    assert_includes messages, "The Barkeep heads to the back."
  end

  test "arrival message shown when NPC enters player room" do
    world = build_world(
      starting_room: "storage",
      rooms: {
        "tavern" => { "name" => "Tavern", "description" => "Tavern.", "npcs" => ["barkeep"], "exits" => { "east" => "storage" } },
        "storage" => { "name" => "Storage", "description" => "Storage.", "exits" => { "west" => "tavern" } }
      },
      npcs: {
        "barkeep" => {
          "name" => "Barkeep",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "tavern", "duration" => 2 },
              { "room" => "storage", "duration" => 2 }
            ],
            "arrive_msg" => "The Barkeep arrives."
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("storage"))

    messages = []
    3.times { messages = told(ClassicGame::NpcMovementProcessor.process(game), USER_ID)[:response] }

    assert_includes messages, "The Barkeep arrives."
  end

  test "no message when NPC moves between rooms player is not in" do
    world = build_world(
      starting_room: "room_c",
      rooms: {
        "room_a" => { "name" => "Room A", "description" => "A.", "npcs" => ["guard"], "exits" => { "east" => "room_b" } },
        "room_b" => { "name" => "Room B", "description" => "B.", "exits" => { "west" => "room_a" } },
        "room_c" => { "name" => "Room C", "description" => "C.", "exits" => {} }
      },
      npcs: {
        "guard" => {
          "name" => "Guard",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "room_a", "duration" => 2 },
              { "room" => "room_b", "duration" => 2 }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("room_c"))

    messages = []
    3.times { messages = told(ClassicGame::NpcMovementProcessor.process(game), USER_ID)[:response] }

    assert_empty messages
  end

  test "default departure message used when custom messages not provided" do
    world = build_world(
      starting_room: "room_a",
      rooms: {
        "room_a" => { "name" => "Room A", "description" => "A.", "npcs" => ["guard"], "exits" => { "east" => "room_b" } },
        "room_b" => { "name" => "Room B", "description" => "B.", "exits" => { "west" => "room_a" } }
      },
      npcs: {
        "guard" => {
          "name" => "Guard",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "room_a", "duration" => 2 },
              { "room" => "room_b", "duration" => 2 }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("room_a"))

    messages = []
    3.times { messages = told(ClassicGame::NpcMovementProcessor.process(game), USER_ID)[:response] }

    assert_includes messages, "The Guard leaves."
  end

  # ─── Combat exclusion test ───────────────────────────────────────────────────

  test "creature in active combat with player does not move" do
    world = build_world(
      starting_room: "cave",
      rooms: {
        "cave" => { "name" => "Cave", "description" => "Cave.", "creatures" => ["wolf"], "exits" => { "east" => "hall" } },
        "hall" => { "name" => "Hall", "description" => "Hall.", "exits" => { "west" => "cave" } }
      },
      creatures: {
        "wolf" => {
          "name" => "Wolf",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "cave", "duration" => 1 },
              { "room" => "hall", "duration" => 1 }
            ]
          }
        }
      }
    )
    combat_state = player_state_in("cave", fighting: "wolf")
    game = build_game(world_data: world, player_id: USER_ID, player_state: combat_state)

    3.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_includes game.room_state("cave")["creatures"], "wolf"
  end

  # ─── Turn counter test ────────────────────────────────────────────────────────

  test "turn counter increments on each process call" do
    world = build_world(
      starting_room: "room_a",
      rooms: { "room_a" => { "name" => "Room A", "description" => "A.", "exits" => {} } }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("room_a"))

    5.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_equal 5, game.turn_count
  end

  # ─── Creature patrol test ─────────────────────────────────────────────────────

  test "movement works for creatures same as NPCs" do
    world = build_world(
      starting_room: "hall",
      rooms: {
        "cave" => { "name" => "Cave", "description" => "Cave.", "creatures" => ["bat"], "exits" => { "east" => "hall" } },
        "hall" => { "name" => "Hall", "description" => "Hall.", "exits" => { "west" => "cave" } }
      },
      creatures: {
        "bat" => {
          "name" => "Bat",
          "movement" => {
            "type" => "patrol",
            "schedule" => [
              { "room" => "cave", "duration" => 2 },
              { "room" => "hall", "duration" => 2 }
            ]
          }
        }
      }
    )
    game = build_game(world_data: world, player_id: USER_ID,
                      player_state: player_state_in("hall"))

    3.times { ClassicGame::NpcMovementProcessor.process(game) }

    assert_not_includes game.room_state("cave")["creatures"], "bat"
    assert_includes game.room_state("hall")["creatures"], "bat"
  end
end
