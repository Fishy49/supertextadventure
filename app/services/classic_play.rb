# frozen_string_literal: true

# What Rails does around the engine: save the new state once, then tell each
# player what they may know. The caller holds the lock on the game.
class ClassicPlay
  def initialize(game)
    @game = game
  end

  def command(seat, text)
    finish seat, ClassicGame::Api.act(game.state, seat.user_id, text, latest_world: game.world.world_data)
  end

  # From the host, who heals or hurts a player
  def change_health(seat, change)
    finish seat, ClassicGame::Api.propose(game.state, "do" => change.positive? ? "heal" : "hurt",
                                                      "player" => seat.user_id, "amount" => change.abs)
  end

  private

    attr_reader :game

    def finish(seat, result)
      game.update!(game_state: result[:state].data)
      restarted = result[:events].any? { |event| event["type"] == "started" }
      game.clear_log if restarted

      result[:events].each { |event| draw(seat, event) }
      tell(result[:events])
      game.game_users.select { |player| restarted || player == seat }.each(&:broadcast_sidebar)
    end

    # Dice and health are shown to everyone as a box
    def draw(seat, event)
      case event["type"]
      when "rolled"
        game.messages.create!(game_user: seat, event_type: "roll", content: "",
                              event_data: DiceRoll.of(event["dice"], event["modifiers"]))
      when "health_changed"
        game.messages.create!(event_type: "health_change",
                              event_data: event.slice("previous_health",
                                                      "current_health").merge("game_user_id" => seat.id))
      end
    end

    # Players who read the same share a message. No game_user, so it reads as the narrator.
    def tell(events)
      for_everyone = events.all? { |event| event["seen_by"] == "everyone" }
      game.game_users.group_by { |seat| ClassicGame::Narrator.story(events, seat.user_id) }.each do |story, seats|
        next if story.blank?

        game.messages.create!(content: story, visible_to_user_ids: (seats.map(&:user_id) unless for_everyone))
      end
    end
end
