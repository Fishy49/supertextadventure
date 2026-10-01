# frozen_string_literal: true

# The library (index), a world's page (show), and the builder (edit).
class WorldsController < ApplicationController
  layout "tavern", except: :edit

  load_and_authorize_resource

  def index
    @worlds = World.visible_to(current_user).includes(:author).order(:name)
    @games_by_world = current_user.games.classic.group(:world_id).count
  end

  def show
    @your_games = current_user.games.where(world: @world).recent_first.includes(:game_users)
    @open_games = Game.classic.where(world: @world).joinable_by_user(current_user).recent_first.includes(:host)
  end

  def new
    @world = World.new(listed: true)
  end

  def edit
    render layout: "world_editor"
  end

  def create
    @world = World.new(world_params.merge(author: current_user))

    if @world.save
      redirect_to edit_world_path(@world), notice: "World created. Now build it."
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @world.update(world_params)
      respond_to do |format|
        format.html { redirect_to world_path(@world), notice: "World updated." }
        format.json { render json: { success: true, message: "World updated successfully" } }
      end
    else
      respond_to do |format|
        format.html { redirect_to world_path(@world), alert: @world.errors.full_messages.join(", ") }
        format.json do
          render json: { success: false, errors: @world.errors.full_messages }, status: :unprocessable_content
        end
      end
    end
  end

  def destroy
    @world.destroy
    redirect_to worlds_path, notice: "World deleted."
  end

  private

    def world_params
      permitted = params.expect(world: %i[name description listed world_data])

      # Parse world_data if it's a string
      if permitted[:world_data].is_a?(String)
        begin
          permitted[:world_data] = JSON.parse(permitted[:world_data])
        rescue JSON::ParserError => e
          # If parsing fails, let validation handle it
          Rails.logger.error "Failed to parse world_data: #{e.message}"
        end
      end

      permitted
    end
end
