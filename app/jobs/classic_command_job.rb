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
        ClassicPlay.new(game).command(message.game_user, message.content)
      end
    end
end
