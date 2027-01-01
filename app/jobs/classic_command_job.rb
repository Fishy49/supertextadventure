# frozen_string_literal: true

class ClassicCommandJob < ApplicationJob
  queue_as :default

  def perform(message_id)
    # Small delay to ensure user message broadcasts first
    sleep(0.1)

    # A RESTART may have cleared the message already
    game = Message.find_by(id: message_id)&.game
    return unless game

    # Jobs can start in any order, so each one plays every waiting line up to
    # its own, oldest first. The next job then finds nothing left to play.
    nil while play_next_line(game.reload, message_id)
  end

  private

    def play_next_line(game, up_to_id)
      game.with_lock do
        message = game.messages.where(pending: true, id: ..up_to_id).oldest.first
        next unless message

        message.update_columns(pending: false) # rubocop:disable Rails/SkipsModelValidations
        play(game, message)
      end
    end

    # The engine plays the command on a copy of the state, and the result is saved once.
    def play(game, message)
      user = message.game_user.user
      result = ClassicGame::Engine.execute(state: game.state, player_id: user.id, command_text: message.content,
                                           latest_world: game.world.world_data)
      game.update!(game_state: result[:state].data)
      game.clear_log if result[:events].any? { |event| event["type"] == "started" }

      show_dice(game, message.game_user, result[:events])
      sync_classic_sidebar(game, user, message.game_user)
      tell(game, result[:events])
    end

    # Players who read the same share a message. No game_user, so it reads as the narrator.
    def tell(game, events)
      for_everyone = events.all? { |event| event["seen_by"] == "everyone" }
      game.game_users.pluck(:user_id).group_by { |id| ClassicGame::Narrator.story(events, id) }.each do |story, ids|
        game.messages.create!(content: story, visible_to_user_ids: (ids unless for_everyone)) if story.present?
      end
    end

    def show_dice(game, game_user, events)
      events.select { |event| event["type"] == "rolled" }.each do |event|
        Message.create!(game: game, game_user: game_user, event_type: "roll", content: "",
                        event_data: DiceRoll.of(event["dice"], event["modifiers"]))
      end
    end

    def sync_classic_sidebar(game, user, game_user)
      new_health = game.state.player_state(user.id)["health"]

      # Sync health without callbacks - the engine already reports health in output
      if new_health != game_user.current_health
        game_user.update_columns(current_health: new_health) # rubocop:disable Rails/SkipsModelValidations
        game_user.reload
      end

      # Broadcast updated player partial (health, room, etc.)
      game_user.broadcast_replace_to(game, :players, target: "game_user_#{game_user.id}",
                                                     partial: "/games/player",
                                                     locals: { game_user: game_user, for_host: false })
      game_user.broadcast_replace_to(game, :host_players, target: "game_user_#{game_user.id}",
                                                          partial: "/games/player",
                                                          locals: { game_user: game_user, for_host: true })

      # A host who plays only subscribes to :host_players, so send the inventory to both.
      game_user.broadcast_replace_to(game, :players, target: "player_inventory_#{user.id}",
                                                     partial: "/games/inventory",
                                                     locals: { game: game, user: user })
      game_user.broadcast_replace_to(game, :host_players, target: "player_inventory_#{user.id}",
                                                          partial: "/games/inventory",
                                                          locals: { game: game, user: user })
    end
end
