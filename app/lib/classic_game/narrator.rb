# frozen_string_literal: true

module ClassicGame
  # The one place that puts events into words.
  class Narrator
    HELP = <<~HELP
      Available commands:

      MOVEMENT: GO/MOVE [direction or exit], N/S/E/W, ENTER, LEAVE, CLIMB
      OBSERVE: LOOK, EXAMINE [object], INVENTORY/I
      ITEMS: TAKE/GET [item], TAKE ALL, DROP [item], USE [item] ON [target]
      CONTAINERS: OPEN [container], CLOSE [container], PUT [item] IN [container]
      INTERACT: TALK TO [npc], ATTACK [creature], GIVE [item] TO [npc]
      COMBAT: ATTACK, DEFEND, FLEE, USE [item] (while in combat)
      GAME: RESTART (reset game to beginning)

      Directions: NORTH/N, SOUTH/S, EAST/E, WEST/W, UP/U, DOWN/D, NE, NW, SE, SW

      Tips: You can use shortcuts (N instead of NORTH, I instead of INVENTORY)
    HELP

    # Told to the player who did it, then to the others who see it. Where
    # nobody did it, all read the first. The world's author may have a "text"
    # for the first.
    TEXTS = {
      "took" => ["You take the %<item>s.", "%<player>s takes the %<item>s."],
      "dropped" => ["You drop the %<item>s.", "%<player>s drops the %<item>s."],
      "put" => ["You put the %<item>s in the %<container>s.", "%<player>s puts the %<item>s in the %<container>s."],
      "opened" => ["You open the %<container>s.", "%<player>s opens the %<container>s."],
      "unlocked" => ["You unlock and open the %<container>s.", "%<player>s unlocks and opens the %<container>s."],
      "closed" => ["You close the %<container>s.", "%<player>s closes the %<container>s."],
      "used" => ["You use the %<item>s.", "%<player>s uses the %<item>s."],
      "healed" => ["You use the %<item>s and recover %<healed>s health!", "%<player>s uses the %<item>s."],
      "gave" => ["%<npc>s accepts the %<item>s.", "%<player>s gives the %<item>s to %<npc>s."],
      "left" => [nil, "%<player>s leaves (%<exit>s)."],
      "arrived" => [nil, "%<player>s arrives."],
      "npc_left" => ["The %<npc>s leaves."],
      "npc_arrived" => ["The %<npc>s arrives."],
      "provoked" => ["The %<creature>s attacks you!", "The %<creature>s attacks %<player>s!"],
      "engaged" => ["You engage the %<creature>s in combat!", "%<player>s engages the %<creature>s in combat!"],
      "struck" => ["You strike the %<creature>s for %<damage>s damage!",
                   "%<player>s strikes the %<creature>s for %<damage>s damage!"],
      "guarded" => ["You raise your guard!", "%<player>s stands guard!"],
      "hurt" => [nil, "The %<creature>s hits %<player>s for %<damage>s damage!"],
      "slain" => ["The %<creature>s collapses!", "%<player>s defeats the %<creature>s!"],
      "fled" => ["The %<creature>s watches you retreat.", "%<player>s flees from the %<creature>s."],
      "died" => ["=== GAME OVER ===\nYou have been defeated by the %<creature>s!\n\nType RESTART to try again.",
                 "%<player>s has been defeated by the %<creature>s!"],
      "perished" => ["=== GAME OVER ===\nYou have died!\n\nType RESTART to try again.", "%<player>s has died!"],
      "vanished" => ["The %<item>s is gone."],
      "appeared" => ["The %<item>s appears."],
      "received" => ["You now have the %<item>s.", "%<player>s now has the %<item>s."],
      "won" => ["=== YOU HAVE WON ===", "=== %<player>s HAS WON ==="],
      "fight_over" => ["The %<creature>s is gone. The fight is over."],
      "exit_shown" => ["A new exit is revealed: %<exit>s."] * 2,
      "inventory" => ["Thine inventory is innith thine sidebar!"],
      "examined" => ["You see nothing special about that."],
      "nodded" => ["%<npc>s nods at you."],
      "shrugged" => ["%<npc>s says: \"I wouldn't know anything about that.\""],
      "grunted" => ["It has no clue what you're saying."],
      "attempted" => ["You attempt the action... Roll to determine the outcome."],
      "already_done" => ["Nothing happens."],
      "help" => [HELP],
      "saved" => ["Your game is saved after every command, so you can stop any time."],
      "restart_asked" => ["Restart the game for everyone? All progress will be lost! Continue? (YES/NO)"],
      "restart_cancelled" => ["Restart cancelled. The game continues..."]
    }.freeze

    # How a creature hits back, after what the player did
    BLOWS = {
      "engaged" => "The %<creature>s strikes first!\nThe creature deals %<damage>s damage!",
      "struck" => "The %<creature>s retaliates for %<damage>s damage!",
      "guarded" => "The %<creature>s attacks but you block most of the damage!\nYou take %<damage>s damage.",
      "cornered" => "You try to flee but the %<creature>s blocks your escape!\n" \
                    "The creature attacks you for %<damage>s damage!",
      "used" => "The %<creature>s attacks for %<damage>s damage!"
    }.freeze

    REFUSALS = {
      "go_where" => "Go where?",
      "take_what" => "Take what?",
      "drop_what" => "Drop what?",
      "use_what" => "Use what?",
      "open_what" => "Open what?",
      "close_what" => "Close what?",
      "put_what" => "Put what in what?",
      "examine_what" => "Examine what?",
      "attack_what" => "Attack what?",
      "talk_to_whom" => "Talk to whom?",
      "give_what" => "Give what to whom?",
      "no_exit" => "You can't go that way.",
      "blocked" => "That way is blocked.",
      "not_here" => "You don't see that here.",
      "not_carried" => "You don't have that.",
      "no_such_item" => "You don't have that item.",
      "nobody_here" => "You don't see anyone like that here.",
      "nothing_to_take" => "There is nothing here to take.",
      "cannot_take" => "You can't take that.",
      "cannot_open" => "You can't open that.",
      "cannot_close" => "You can't close that.",
      "cannot_hold" => "You can't put anything in that.",
      "already_open" => "It's already open.",
      "already_closed" => "It's already closed.",
      "locked" => "It's locked.",
      "closed" => "It's closed.",
      "no_use_here" => "You can't use that here.",
      "no_use_there" => "You can't use that there.",
      "use_on_what" => "Use the %<item>s on what?",
      "no_effect" => "That won't do anything.",
      "nothing_happens" => "Nothing happens.",
      "exit_known" => "You've already discovered that.",
      "not_talking" => "%<npc>s doesn't seem interested in talking.",
      "no_answer" => "%<npc>s doesn't know anything about that.",
      "not_wanted" => "%<npc>s doesn't want that.",
      "no_creature" => "You don't see that creature here.",
      "fighting" => "In combat, you can: ATTACK, DEFEND, FLEE, USE [item], or EXAMINE/INVENTORY/LOOK",
      "no_use_in_fight" => "You can't use that in combat.",
      "broken_dice" => "Invalid world data: dice roll missing on_success or on_failure.",
      "nothing_to_roll" => "Nothing to roll for.",
      "roll_first" => "You need to ROLL first. Type ROLL to roll the dice.",
      "dead" => "You are dead. Type RESTART to try again.",
      "not_understood" => "I don't understand '%<typed>s'. Type HELP for available commands.",
      "yes_or_no" => "Please answer YES or NO."
    }.freeze

    # All of these events that the reader may know of
    def self.story(events, reader)
      events.select { |event| Event.seen_by?(event, reader) }
            .filter_map { |event| new(event, reader).words.presence }.join("\n\n")
    end

    def initialize(event, reader)
      @event = event
      @mine = event["player"].nil? || event["player"]["id"] == reader.to_s
    end

    def words
      case event["type"]
      when "refused" then event["text"] || fill(REFUSALS.fetch(event["reason"]))
      when "started" then started
      when "looked" then room
      when "outcome" then outcome
      when "took" then event["items"].map { |item| told("took", item: item["name"]) }.join("\n")
      when "used" then told(event["healed"] ? "healed" : "used")
      when "opened" then opened
      when "gave" then gave
      when "engaged" then engaged
      when "hurt" then mine ? hurt : told
      when "slain" then [told, listing("The creature drops", event["loot"])].compact.join("\n")
      when "died" then told(event["creature"] ? "died" : "perished")
      when "fled" then mine ? "You flee from combat!\n#{told}" : told
      when "won" then [event["text"], fill(TEXTS["won"][mine ? 0 : 1])].compact.join("\n\n")
      when "said" then said
      when "examined" then examined
      when "attempted" then "#{told}\nType ROLL to roll the dice."
      else told
      end
    end

    private

      attr_reader :event, :mine

      def told(key = event["type"], **facts)
        own, others = TEXTS[key]
        return fill(others, **facts) unless mine

        event["text"] || fill(own, **facts)
      end

      def fill(template, **facts)
        return unless template

        names = event.transform_values { |value| value.is_a?(Hash) ? value["name"] || "Someone" : value }
        format(template, exit: event["exit"]&.upcase, **names.except("exit").symbolize_keys, **facts)
      end

      def listing(label, things)
        "#{label}: #{things.pluck('name').join(', ')}" if things.any?
      end

      def engaged
        return told unless mine && event["first"]

        "#{told}\n\nYou strike first! What do you do?\nCommands: ATTACK, DEFEND, FLEE, USE [item]"
      end

      def hurt
        blow = fill(BLOWS.fetch(event["after"]))
        return blow if event["health"].zero?

        "#{blow}\nYour health: #{event['health']}/#{event['max_health']}\n\n" \
          "What do you do? (ATTACK, DEFEND, FLEE, USE [item])"
      end

      def gave
        return told unless event["reward"]

        told + fill(" In return, %<npc>s gives #{mine ? 'you' : '%<player>s'} a %<reward>s.")
      end

      def said
        hint = "You could ask about: #{event['topics'].join(', ')}." if event["topics"].any?
        [fill("%<npc>s says: \"%<text>s\""), hint].compact.join("\n\n")
      end

      def examined
        contents = event["contents"]
        inside = contents && (listing("Inside you see", contents) || event["empty_text"] || "It's empty.")
        health = "The creature appears to be at #{event['health']}% health." if event["health"]
        [told, inside, health].compact.join("\n\n")
      end

      def opened
        [told(event["unlocked"] ? "unlocked" : "opened"), (listing("Inside you see", event["contents"]) if mine)]
          .compact.join("\n\n")
      end

      def started
        [("=== GAME RESTARTED ===" if event["again"]), room, "Type HELP for available commands."].compact.join("\n\n")
      end

      def room
        room = event["room"]
        exits = room["exits"].map { |exit| { "name" => exit["direction"].upcase } }
        [
          "=== #{room['name']} ===", room["description"], event["welcome"],
          listing("You see", room["items"]), listing("Present", room["npcs"]), listing("Creatures", room["creatures"]),
          listing("Also here", (room["players"] || []).select { |player| player["name"] }),
          room["exits"].pluck("text").compact.join("\n"), listing("Exits", exits)
        ].compact_blank.join("\n\n")
      end

      def outcome
        "You rolled a #{event['total']}. #{event['success'] ? 'Success!' : 'Failed.'}\n#{event['text']}"
      end
  end
end
