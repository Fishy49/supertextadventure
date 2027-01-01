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

    TEXTS = {
      "help" => HELP,
      "saved" => "Your game is saved after every command, so you can stop any time.",
      "restart_asked" => "Restart the game for everyone? All progress will be lost! Continue? (YES/NO)",
      "restart_cancelled" => "Restart cancelled. The game continues..."
    }.freeze

    REFUSALS = {
      "dead" => "You are dead. Type RESTART to try again.",
      "not_understood" => "I don't understand '%<typed>s'. Type HELP for available commands.",
      "nothing_to_roll" => "Nothing to roll for.",
      "roll_first" => "You need to ROLL first. Type ROLL to roll the dice.",
      "yes_or_no" => "Please answer YES or NO."
    }.freeze

    # All of these events that the reader may know of
    def self.story(events, reader)
      events.select { |event| Event.seen_by?(event, reader) }.filter_map { |event| new(event).words }.join("\n\n")
    end

    def initialize(event)
      @event = event
    end

    def words
      case event["type"]
      when "refused" then event["text"] || fill(REFUSALS.fetch(event["reason"]))
      when "started" then started
      when "outcome" then outcome
      else event["text"] || TEXTS[event["type"]]
      end
    end

    private

      attr_reader :event

      def fill(template)
        format(template, event.symbolize_keys)
      end

      def started
        [("=== GAME RESTARTED ===" if event["again"]), event["text"]].compact.join("\n\n")
      end

      def outcome
        "You rolled a #{event['total']}. #{event['success'] ? 'Success!' : 'Failed.'}\n#{event['text']}"
      end
  end
end
