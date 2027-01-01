# frozen_string_literal: true

class MessagesController < ApplicationController
  before_action :set_game
  before_action :require_game_participant

  def index
    @pagy, @messages = pagy(Message.for_game(@game).visible_to(current_user), items: 10)
  end

  def create
    return head :forbidden if @game_user&.can_message == false

    # Who is speaking comes from the session, never from the form. A host
    # without a seat has no game_user and speaks as the narrator.
    @game.messages.create(message_params.merge(game_user: @game_user))

    respond_to do |format|
      format.turbo_stream { head :ok }
    end
  end

  private

    def set_game
      game_id = params[:game_id] || params.dig(:message, :game_id)
      @game = Game.where(id: game_id).or(Game.where(uuid: game_id)).first!
    end

    def require_game_participant
      @game_user = @game.game_user(current_user)

      head :forbidden unless @game_user || @game.host?(current_user)
    end

    def message_params
      params.expect(message: [:content])
    end
end
