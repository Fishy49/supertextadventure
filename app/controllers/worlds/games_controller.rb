# frozen_string_literal: true

module Worlds
  # Starting a classic game in a world: solo, or with friends in open seats.
  class GamesController < ApplicationController
    layout "tavern"

    MAX_SEATS = 6

    before_action :set_world

    def new
      unless @world.playable?
        return redirect_to world_path(@world), alert: "This world needs fixing before it can be played."
      end

      @mode = "solo"
      @game = @world.games.build(created_by: current_user.id, max_players: 4)
      @next_number = next_number
    end

    def create
      @mode = wizard_params[:mode] == "friends" ? "friends" : "solo"
      @game = @world.games.build(game_attributes)

      if @game.save
        redirect_to game_url(id: @game.uuid)
      else
        @next_number = next_number
        render :new, status: :unprocessable_content
      end
    end

    private

      def set_world
        @world = World.find(params.expect(:world_id))
        authorize! :read, @world
      end

      def wizard_params
        params.expect(game: %i[mode max_players join_policy name])
      end

      def game_attributes
        friends = @mode == "friends"
        listed = friends && wizard_params[:join_policy] == "listed"

        {
          created_by: current_user.id,
          game_type: :classic,
          name: wizard_params[:name].presence,
          max_players: friends ? wizard_params[:max_players].to_i.clamp(2, MAX_SEATS) : 1,
          join_policy: listed ? "listed" : "invite_only",
          status: friends ? "open" : "closed",
          host_display_name: "The Narrator",
          enable_hp: true,
          starting_hp: 10
        }
      end

      def next_number
        current_user.hosted_games.where(world: @world).count + 1
      end
  end
end
