# frozen_string_literal: true

class GameUsersController < ApplicationController
  before_action :set_game_user, except: :mute_or_unmute_all_players
  before_action :require_host

  def update
    @game_user.update(can_message: game_user_params[:can_message] == "true")
    change_health(game_user_params[:heal].to_i - game_user_params[:damage].to_i)

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("game_user_#{@game_user.id}", partial: "/games/player",
                                                                                locals: {
                                                                                  game_user: @game_user,
                                                                                  for_host: true
                                                                                })
      end
      format.html
    end
  end

  def mute_or_unmute_all_players
    game = Game.find(params.expect(:game_id))

    game.game_users.update_all(can_message: game_user_params[:can_message] == "true") # rubocop:disable Rails/SkipsModelValidations

    game.broadcast_updated_player_list

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(:players,
                                                  partial: "/games/players",
                                                  locals: {
                                                    game_users: game.game_users.joined,
                                                    for_host: true
                                                  })
      end
      format.html
    end
  end

  private

    def change_health(change)
      return if change.zero?

      game = @game_user.game
      if game.classic?
        game.with_lock { ClassicPlay.new(game).change_health(@game_user, change) }
      else
        @game_user.update(current_health: @game_user.current_health + change)
      end
    end

    def set_game_user
      @game_user = GameUser.find(params.expect(:id))
    end

    def require_host
      game = @game_user&.game || Game.find(params.expect(:game_id))
      head :forbidden unless game.host?(current_user)
    end

    def game_user_params
      params.expect(game_user: %i[heal damage can_message])
    end
end
