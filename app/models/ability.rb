# frozen_string_literal: true

class Ability
  include CanCan::Ability

  def initialize(user)
    can %i[new create], User

    return if user.blank?

    can :manage, SetupToken if user.is_owner?

    can %i[index lobby], Game
    can :join, Game, status: "open"
    can :manage, Game, host: user
    can :show, Game, { game_users: { user: user } }

    can %i[read create], World
    can %i[update edit destroy], World, author_id: user.id
    can :manage, World if user.is_owner?

    can :create, GameUser
    can :update, GameUser, { game: { host: user } }
  end
end
