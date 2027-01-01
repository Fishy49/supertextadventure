# frozen_string_literal: true

class GamesController < ApplicationController
  layout "tavern", only: %i[index new create lobby]

  load_resource find_by: :uuid
  authorize_resource

  before_action :set_game, except: %i[index new create]

  rescue_from CanCan::AccessDenied, with: :handle_access_denied

  def index
    @hosted_games = current_user.hosted_games.load_async
    @joined_games = current_user.joined_games.where.not(created_by: current_user.id).load_async
    @joinable_games = Game.joinable_by_user(current_user).where.not(id: @joined_games.ids).load_async
  end

  def join
    authorize! :join, @game
    return redirect_to game_url(id: @game.uuid) if @game.user_in_game?(current_user)

    @game.with_lock do
      if @game.can_user_join?(current_user)
        game_user_params = {
          user_id: current_user.id,
          character_name: params[:character_name],
          character_description: params[:character_description]
        }

        @game_user = @game.game_users.create(game_user_params)
      end

      @game.update(status: :closed) if @game_user&.valid? && @game.max_players?
    end

    respond_to do |format|
      if @game_user&.valid?
        format.html { redirect_to game_url(id: @game.uuid), notice: t(:ye_joined) }
      else
        format.html { redirect_to tavern_url, notice: t(:join_failed) }
      end
    end
  end

  def lobby
    authorize! :lobby, @game
  end

  def show
    if @game.host?(current_user)
      @game.update(host_active_at: DateTime.now)
    else
      @game.game_user(current_user).update(active_at: DateTime.now)
    end

    @pagy, @messages = pagy(Message.for_game(@game).visible_to(current_user), items: 10)
  end

  def new
    @game = Game.new
  end

  def edit; end

  def create
    @game = Game.new(game_params.merge(host: current_user))

    respond_to do |format|
      if @game.save
        format.html { redirect_to game_url(id: @game.uuid) }
      else
        format.html { render :new, status: :unprocessable_content }
      end
    end
  end

  def update
    if @game.update(game_params)
      redirect_to game_url(id: @game.uuid)
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    game_dom_id = helpers.dom_id(@game)
    @game.destroy

    respond_to do |format|
      format.html { redirect_to games_url, notice: t(:game_destroyed) }
      format.json { head :no_content }
      format.turbo_stream { render turbo_stream: turbo_stream.remove(game_dom_id) }
    end
  end

  def debug_state
    return head :forbidden unless Rails.env.local?

    render json: { state: @game.game_state }
  end

  def update_debug_state
    return head :forbidden unless Rails.env.local?

    @game.update!(game_state: params.expect(state: {}))
    render json: { success: true }
  end

  private

    def set_game
      @game = Game.where(id: params[:id]).or(Game.where(uuid: params[:id])).first!
    end

    def game_params
      params.expect(game: %i[uuid name game_type status opened_at closed_at
                             is_friends_only max_players description host_display_name
                             current_context is_current_context_ascii enable_hp starting_hp world_id])
    end

    def handle_access_denied(exception)
      respond_to do |format|
        format.html { redirect_to root_path, alert: exception.message }
        format.json { head :forbidden }
        format.turbo_stream do
          render turbo_stream: turbo_stream.append("flash",
                                                   partial: "shared/turbo_flash",
                                                   locals: { message: "Away with ye! Ye lack the authority for that." })
        end
      end
    end
end
