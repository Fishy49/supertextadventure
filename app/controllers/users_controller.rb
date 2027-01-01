# frozen_string_literal: true

class UsersController < ApplicationController
  layout "portal", only: %i[new activate]

  skip_before_action :require_login, only: %i[new activate create]

  before_action :set_user, only: %i[show edit update destroy]
  before_action :require_owner, only: %i[index destroy]
  before_action :require_self_or_owner, only: %i[edit update]

  # GET /users
  def index
    @users = User.all
  end

  # GET /users/activate
  def activate
    @token = SetupToken.active.find_by(uuid: params[:code])

    respond_to do |format|
      if @token.blank?
        format.html { redirect_to root_url, notice: t(:token_link_invalid) }
      else
        @user = User.new
        format.html { render :new }
      end
    end
  end

  # GET /users/1
  def show; end

  # GET /users/new
  def new
    @user = User.new
  end

  # GET /users/1/edit
  def edit; end

  # POST /users
  def create
    @user = User.new(user_params)
    token = SetupToken.active.find_by(uuid: params[:code])

    respond_to do |format|
      if token.blank?
        format.html { redirect_to root_url, notice: t(:token_link_invalid) }
      elsif @user.save
        token.update(user_id: @user.id)
        format.html { redirect_to root_url, notice: "#{@user.username} is now registered for adventure." }
      else
        format.html { render :new, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /users/1
  def update
    if @user.update(user_params)
      redirect_to user_url(@user), notice: t(:user_updated)
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /users/1
  def destroy
    @user.destroy

    redirect_to users_url, notice: t(:user_destroyed)
  end

  private

    def set_user
      @user = User.find(params.expect(:id))
    end

    def require_self_or_owner
      return if @user == current_user || current_user&.is_owner?

      redirect_to root_path, notice: t(:away_with_ye)
    end

    def user_params
      params.expect(user: %i[username password password_confirmation code])
    end
end
