# frozen_string_literal: true

require "test_helper"

module ClassicGame
  # Who reads what. Ann acts, Bob is in the room with her, Cid is next door.
  class EventTest < ActiveSupport::TestCase
    include ClassicGameTestHelper

    setup do
      exits = { "north" => "hall", "west" => { "to" => "attic", "hidden" => true },
                "east" => { "to" => "attic", "use_item" => "key", "on_unlock" => "The key turns with a groan." } }
      win = { "message" => "The lid pops open.", "sets_flag" => "popped" }
      crow = { "name" => "Crow", "health" => 9, "description" => "It stares." }
      cook = { "name" => "Cook", "description" => "Round and red.", "accepts_item" => "gem", "gives_item" => "key",
               "dialogue" => { "greeting" => "Hungry?", "topics" => { "soup" => { "text" => "Too salty.", "leads_to" => ["salt"] }, "salt" => { "text" => "Hm." } } } }
      guard = { "name" => "Guard", "description" => "Stiff.", "dialogue" => { "topics" => { "king" => { "requires_flag" => "trusted" } } } }
      @game = build_game(world_data: build_world(
        npcs: { "cook" => cook, "guard" => guard }, creatures: { "crow" => crow },
        rooms: { "cellar" => { "name" => "Cellar", "description" => "Damp.", "exits" => exits, "items" => %w[lamp rope lever statue],
                               "npcs" => %w[cook guard], "creatures" => ["crow"] },
                 "hall" => { "name" => "Hall", "description" => "Long.", "exits" => { "south" => "cellar" } },
                 "attic" => { "name" => "Attic", "description" => "Dusty.", "exits" => {} } },
        items: { "lamp" => { "name" => "Lamp" }, "rope" => { "name" => "Rope" }, "key" => { "name" => "Key" },
                 "statue" => { "name" => "Statue", "takeable" => false, "cant_take_msg" => "It weighs a ton." },
                 "box" => { "name" => "Box", "is_container" => true, "contents" => ["gem"] }, "gem" => { "name" => "Gem" },
                 "map" => { "name" => "Map", "description" => "Old.", "on_examine" => { "reveals_exit" => "west", "text" => "An X!" } },
                 "potion" => { "name" => "Potion", "consumable" => true, "on_use" => { "type" => "heal", "amount" => 5 } },
                 "pick" => { "name" => "Pick", "dice_roll" => { "dc" => 1, "on_success" => win, "on_failure" => win } },
                 "lever" => { "name" => "Lever", "takeable" => false, "reveals_exit" => { "direction" => "west", "message" => "Clunk!" } } }
      ))
      @game.seat(1 => "Ann", 2 => "Bob", 3 => "Cid")
      @game.player_state(1).merge!("inventory" => %w[box key potion pick], "health" => 7)
      @game.player_state(3)["current_room"] = "hall"
    end

    test "what happens to things is seen by everyone in the room" do
      assert_told "take lamp", "You take the Lamp.", "Ann takes the Lamp."
      assert_told "drop lamp", "You drop the Lamp.", "Ann drops the Lamp."
      assert_told "take all", "You take the Rope.\nYou take the Lamp.", "Ann takes the Rope.\nAnn takes the Lamp."
      assert_told "open box", "You open the Box.\n\nInside you see: Gem", "Ann opens the Box."
      assert_told "put rope in box", "You put the Rope in the Box.", "Ann puts the Rope in the Box."
      assert_told "close box", "You close the Box.", "Ann closes the Box."
      assert_told "use potion", "You use the Potion and recover 3 health!", "Ann uses the Potion."
      assert_told "use key on east", "The key turns with a groan.", "Ann uses the Key."
      assert_told "use lever", "Clunk!", "A new exit is revealed: WEST."
    end

    test "reaching the goal is told to everyone" do
      @game.world["goal"] = { "item" => "lamp", "text" => "Light at last!" }

      assert_told "take lamp", "You take the Lamp.\n\nLight at last!\n\n=== YOU HAVE WON ===",
                  "Ann takes the Lamp.\n\nLight at last!\n\n=== Ann HAS WON ===", "Light at last!\n\n=== Ann HAS WON ==="
    end

    test "coming and going is seen in the room left and in the room entered" do
      assert_told "north", "=== Hall ===\n\nLong.\n\nAlso here: Cid\n\nExits: SOUTH", "Ann leaves (NORTH).", "Ann arrives."
      events = type("south")
      assert_equal(["Ann arrives.", "Ann leaves (SOUTH)."], [2, 3].map { |id| told(events, id)[:response] })
    end

    test "a patrol is seen by everyone in the room, whoever typed the command" do
      @game.world["npcs"]["cook"]["movement"] = { "type" => "patrol", "depart_msg" => "The Cook shuffles off.",
                                                  "schedule" => [{ "room" => "cellar" }, { "room" => "hall" }] }
      type("inventory")

      assert_told "inventory", "Thine inventory is innith thine sidebar!\n\nThe Cook shuffles off.", "The Cook shuffles off.", "The Cook arrives."
    end

    test "looking around is private" do
      assert_told "look", "=== Cellar ===\n\nDamp.\n\nYou see: Lamp, Rope, Lever, Statue\n\nPresent: Cook, Guard\n\nCreatures: Crow\n\n" \
                          "Also here: Bob\n\nExits: NORTH, EAST", ""
    end

    test "a gift is seen by everyone in the room" do
      @game.player_state(1)["inventory"] << "gem"

      assert_told "give gem to cook", "Cook accepts the Gem. In return, Cook gives you a Key.",
                  "Ann gives the Gem to Cook. In return, Cook gives Ann a Key."
    end

    test "what a player learns is private" do
      assert_told "talk to cook", 'Cook says: "Hungry?"', ""
      assert_told "ask cook about soup", "Cook says: \"Too salty.\"\n\nYou could ask about: salt.", ""
      assert_told "talk to guard", "Guard nods at you.", ""
      assert_told "ask guard about king", "Guard says: \"I wouldn't know anything about that.\"", ""
      assert_told "talk to crow", "It has no clue what you're saying.", ""
      assert_told "examine cook", "Round and red.", ""
      assert_told "examine box", "You see nothing special about that.", ""
      assert_told "inventory", "Thine inventory is innith thine sidebar!", ""
    end

    test "a hidden exit that one player finds is there for everyone in the room" do
      @game.player_state(1)["inventory"] << "map"

      assert_told "examine map", "An X!\n\nA new exit is revealed: WEST.", "A new exit is revealed: WEST."
      assert_told "examine map", "Old.", ""
    end

    test "a fight is seen by everyone in the room, and only the fighter is asked what to do" do
      ask = "What do you do? (ATTACK, DEFEND, FLEE, USE [item])"
      @game.player_state(1).merge!("health" => 100, "max_health" => 100)
      @game.world["creatures"]["crow"].merge!("health" => 1000, "attack" => 3, "aggro_text" => "Caw!", "hostile" => true)

      events = type("inventory")
      assert_equal "Thine inventory is innith thine sidebar!\n\nCaw!\n\nYou engage the Crow in combat!", told(events, 1)[:response][0, 78]
      assert_match(/\AThe Crow attacks Ann!\n\nAnn engages the Crow in combat!/, told(events, 2)[:response])

      assert_fight "attack", %r{\AYou strike the Crow for \d damage!\n\nThe Crow retaliates for \d damage!\nYour health: \d+/100},
                   /\AAnn strikes the Crow for \d damage!\n\nThe Crow hits Ann for \d damage!\z/
      assert_includes told(type("defend"), 1)[:response], "You raise your guard!\n\nThe Crow attacks but you block most of the damage!"
      assert_fight "use potion", /\AYou can't use that in combat\.\z/, /\A\z/
      assert_fight "defend", /#{Regexp.escape(ask)}\z/, /\AAnn stands guard!\n\nThe Crow hits Ann for \d damage!\z/
      events = type("flee") until events.last["type"] == "fled"
      assert_equal(["You flee from combat!\nThe Crow watches you retreat.", "Ann flees from the Crow.", ""],
                   [1, 2, 3].map { |id| told(events, id)[:response] })
    end

    test "the end of a fight is seen by everyone in the room" do
      @game.world["creatures"]["crow"]["loot"] = ["gem"]
      @game.player_state(1).merge!("fighting" => "crow", "health" => 100)
      @game.player_state(2)["fighting"] = "crow"
      @game.data["creature_health"]["crow"] = 1

      assert_told "attack", "The Crow collapses!\nThe creature drops: Gem", "Ann defeats the Crow!\nThe creature drops: Gem"
      over = execute_engine(@game, FakeUser.new(2), "attack")[:events]
      assert_equal(["", "The Crow is gone. The fight is over."], [1, 2].map { |id| told(over, id)[:response] })
    end

    test "a death is seen by everyone in the room" do
      @game.player_state(1).merge!("fighting" => "crow", "health" => 1)

      events = type("defend")

      assert_includes told(events, 1)[:response], "\n\n=== GAME OVER ===\nYou have been defeated by the Crow!\n\nType RESTART to try again."
      assert_match(/Ann has been defeated by the Crow!\z/, told(events, 2)[:response])
      assert_equal "", told(events, 3)[:response]
    end

    test "an attempt is private, the dice are for everyone and the outcome is private again" do
      assert_told "use pick", "You attempt the action... Roll to determine the outcome.\nType ROLL to roll the dice.", ""

      events = type("roll")
      assert_equal(["everyone", ["1"]], events.pluck("seen_by"))
      assert_equal %w[dice modifiers], events.first.keys - %w[type seen_by player]
      assert_match(/\AYou rolled a \d+\. Success!\nThe lid pops open\.\z/, told(events, 1)[:response])
      assert_equal "", told(events, 2)[:response]

      assert_told "use pick", "Nothing happens.", ""
    end

    test "a refusal and talk about the game are private" do
      assert_told "take statue", "It weighs a ton.", ""
      assert_told "take banana", "You don't see that here.", ""
      assert_told "help", Narrator::HELP, ""
      assert_told "save", "Your game is saved after every command, so you can stop any time.", ""
      assert_told "restart", "Restart the game for everyone? All progress will be lost! Continue? (YES/NO)", ""
      assert_told "no", "Restart cancelled. The game continues...", ""
    end

    test "a restart is for everyone, and nobody loses their name" do
      type("restart")
      events = type("yes")

      assert_equal(["everyone"], events.pluck("seen_by"))
      assert_match(/\A=== GAME RESTARTED ===/, told(events, 3)[:response])
      assert_told "take lamp", "You take the Lamp.", "Ann takes the Lamp.", "Ann takes the Lamp."
    end

    private

      def type(text)
        execute_engine(@game, FakeUser.new(1), text)[:events]
      end

      def assert_fight(text, ann, bob)
        events = type(text)
        assert_match(ann, told(events, 1)[:response])
        assert_match(bob, told(events, 2)[:response])
        assert_equal "", told(events, 3)[:response]
      end

      def assert_told(text, ann, bob, cid = "")
        events = type(text)

        assert_equal(events, JSON.parse(events.to_json))
        assert_equal([ann, bob, cid], [1, 2, 3].map { |id| told(events, id)[:response] }, text)
      end
  end
end
