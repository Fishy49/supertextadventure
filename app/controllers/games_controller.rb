# frozen_string_literal: true

# Tables (chat games) live here: the tavern, opening a table, its settings,
# and the table page with the invite link. The play screen (show) and the
# join flow serve classic games too.
class GamesController < ApplicationController
  layout "tavern", only: %i[index new create edit update lobby]

  load_resource find_by: :uuid
  authorize_resource
  skip_authorize_resource only: %i[debug_state update_debug_state]

  before_action :set_game, except: %i[index new create]

  rescue_from CanCan::AccessDenied, with: :handle_access_denied

  def index
    @hosted = current_user.hosted_games.chat.recent_first.includes(:host)
    @seated = current_user.joined_games.chat.where.not(created_by: current_user.id).recent_first.includes(:host)
    @open_tables = Game.chat.joinable_by_user(current_user).recent_first.includes(:host)
  end

  def join
    authorize! :join, @game

    @game.with_lock do
      if @game.can_user_join?(current_user)
        @game_user = @game.game_users.create(
          user_id: current_user.id,
          character_name: params[:character_name],
          character_description: params[:character_description]
        )
      end
    end

    if @game_user&.valid?
      redirect_to game_url(id: @game.uuid), notice: t(:ye_joined)
    else
      redirect_to game_lobby_url(id: @game.uuid), notice: t(:join_failed)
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

    @pagy, @messages = pagy(Message.for_game(@game), items: 10)
  end

  def new
    @game = Game.new(created_by: current_user.id, game_type: :chat, max_players: 6,
                     join_policy: :invite_only, status: "open", enable_hp: true, starting_hp: 10)
  end

  def edit
    redirect_to game_lobby_path(id: @game.uuid) if @game.classic?
  end

  def create
    @game = Game.new(game_params)
    @game.status = "open" if @game.status.blank?

    if @game.save
      redirect_to game_lobby_url(id: @game.uuid)
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @game.update(update_params)
      redirect_to game_lobby_url(id: @game.uuid), notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    back = @game.classic? && @game.world ? world_path(@game.world) : tavern_path
    game_dom_id = helpers.dom_id(@game)
    @game.destroy

    respond_to do |format|
      format.html { redirect_to back, notice: t(:game_destroyed) }
      format.json { head :no_content }
      format.turbo_stream { render turbo_stream: turbo_stream.remove(game_dom_id) }
    end
  end

  def debug_state
    return head :forbidden unless Rails.env.development?

    render json: { state: @game.game_state }
  end

  def update_debug_state
    return head :forbidden unless Rails.env.development?

    @game.update!(game_state: params[:state])
    render json: { success: true }
  end

  private

    def set_game
      @game = Game.where(id: params[:id]).or(Game.where(uuid: params[:id])).first!
    end

    # Opening a table: the host is you and the type is chat, whatever the form says.
    def game_params
      table_params.merge(created_by: current_user.id, game_type: "chat")
    end

    def update_params
      table_params
    end

    def table_params
      params.expect(game: %i[name description host_display_name max_players join_policy status
                             enable_hp starting_hp])
    end

    def handle_access_denied(exception)
      respond_to do |format|
        format.html { redirect_to root_path, alert: exception.message }
        format.turbo_stream do
          render turbo_stream: turbo_stream.append("flash",
                                                   partial: "shared/turbo_flash",
                                                   locals: { message: "Away with ye! Ye lack the authority for that." })
        end
      end
    end
end
