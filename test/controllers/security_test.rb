# frozen_string_literal: true

require "test_helper"

class SecurityTest < ActionDispatch::IntegrationTest
  # ─── Unauthenticated access redirects to login ──────────────────────────────

  test "unauthenticated GET /tavern redirects to login" do
    get tavern_url
    assert_redirected_to root_path
    assert_equal I18n.t(:login_required), flash[:notice]
  end

  test "unauthenticated GET /games redirects to login" do
    get games_url
    assert_redirected_to root_path
  end

  test "unauthenticated GET /games/list redirects to login" do
    get games_list_url
    assert_redirected_to root_path
  end

  test "unauthenticated GET /users redirects to login" do
    get users_url
    assert_redirected_to root_path
  end

  test "unauthenticated GET /users/:id redirects to login" do
    get user_url(users(:player1))
    assert_redirected_to root_path
  end

  test "unauthenticated GET /setup_tokens redirects to login" do
    get setup_tokens_url
    assert_redirected_to root_path
  end

  test "unauthenticated GET /worlds redirects to login" do
    get worlds_url
    assert_redirected_to root_path
  end

  test "unauthenticated GET /worlds/:id/edit redirects to login" do
    get edit_world_url(worlds(:qa_test_world))
    assert_redirected_to root_path
  end

  test "unauthenticated POST /messages redirects to login" do
    post create_message_url, params: { message: { game_id: games(:classic_open).id, content: "hack" } }
    assert_redirected_to root_path
  end

  test "unauthenticated PATCH /game_users/:id redirects to login" do
    patch game_user_url(game_users(:owner_in_classic_open)),
          params: { game_user: { heal: 10, damage: 0, can_message: "true" } }
    assert_redirected_to root_path
  end

  # ─── Public routes remain accessible ────────────────────────────────────────

  test "login page is accessible without auth" do
    get root_url
    assert_response :ok
  end

  test "setup page is accessible when no owner exists" do
    User.where(is_owner: true).update_all(is_owner: false) # rubocop:disable Rails/SkipsModelValidations
    get setup_url
    assert_response :ok
  end

  test "activation link is accessible without auth" do
    token = SetupToken.create!
    get user_activation_url(code: token.uuid)
    assert_response :ok
  end

  # ─── Setup re-entry blocked ────────────────────────────────────────────────

  test "setup page redirects when owner already exists" do
    assert User.exists?(is_owner: true)
    log_in_as users(:owner)

    get setup_url
    assert_redirected_to root_path
  end

  # ─── Authorization: users can only edit themselves ─────────────────────────

  test "non-owner cannot edit another user" do
    log_in_as users(:player1)

    get edit_user_url(users(:player2))
    assert_redirected_to root_path
  end

  test "user can edit their own profile" do
    log_in_as users(:player1)

    get edit_user_url(users(:player1))
    assert_response :ok
  end

  test "owner can edit any user" do
    log_in_as users(:owner)

    get edit_user_url(users(:player1))
    assert_response :ok
  end

  # ─── Authorization: only owner can list/destroy users ──────────────────────

  test "non-owner cannot access user index" do
    log_in_as users(:player1)

    get users_url
    assert_redirected_to root_path
  end

  test "owner can access user index" do
    log_in_as users(:owner)

    get users_url
    assert_response :ok
  end

  # ─── Authorization: only owner can touch worlds ───────────────────────────

  test "non-owner cannot see, change or delete a world" do
    log_in_as users(:player1)
    world = worlds(:qa_test_world)

    get worlds_url
    assert_redirected_to root_path
    get edit_world_url(world)
    assert_redirected_to root_path
    patch world_url(world), params: { world: { name: "Mine now" } }
    assert_redirected_to root_path
    assert_no_difference("World.count") { delete world_url(world) }
    assert_equal "QA Test World", world.reload.name
  end

  test "owner can open and delete a world" do
    log_in_as users(:owner)

    world = World.create!(name: "Spare", description: "Nobody plays it")

    get edit_world_url(world)
    assert_response :ok
    assert_difference("World.count", -1) { delete world_url(world) }
  end

  # ─── Host-only controller access ──────────────────────────────────────────

  test "non-host cannot update current context" do
    log_in_as users(:player1)
    game = games(:classic_open)

    patch game_update_context_url(game_id: game.id),
          params: { game: { current_context: "hacked" } }
    assert_response :forbidden
  end

  test "non-host cannot mute players" do
    log_in_as users(:player1)
    game = games(:classic_open)

    patch game_users_mute_or_unmute_url(game_id: game.id),
          params: { game_user: { can_message: "false" } }
    assert_response :forbidden
  end

  # ─── Message access requires game participation ────────────────────────────

  test "non-participant cannot post messages to a game" do
    log_in_as users(:player2)
    game = games(:classic_open)

    post create_message_url,
         params: { message: { game_id: game.id, content: "intruder" } }
    assert_response :forbidden
  end

  test "a player always posts as themselves" do
    game = chat_game
    ann = game.game_users.create!(user: users(:player1), character_name: "Ann")
    bob = game.game_users.create!(user: users(:player2), character_name: "Bob")
    log_in_as users(:player1)

    say game, "as Bob", game_user_id: bob.id
    say game, "as the narrator", game_user_id: nil
    say game, "as nobody"

    assert_equal [ann.id], game.messages.distinct.pluck(:game_user_id)
  end

  test "a muted player cannot post" do
    game = chat_game
    game.game_users.create!(user: users(:player1), character_name: "Ann", can_message: false)
    log_in_as users(:player1)

    assert_no_difference("Message.count") { say game, "let me speak" }
    assert_response :forbidden
  end

  test "a player cannot post into a game they are not in" do
    mine = chat_game
    mine.game_users.create!(user: users(:player1), character_name: "Ann")
    theirs = chat_game
    log_in_as users(:player1)

    post create_message_url(game_id: mine.id), params: { message: { game_id: theirs.id, content: "sneaky" } },
                                               headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_empty theirs.messages
  end

  test "nobody can take over or create a game in someone else's name" do
    game = chat_game
    log_in_as users(:player1)

    patch game_url(id: game.uuid), params: { game: { created_by: users(:player1).id } },
                                   headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_equal users(:owner).id, game.reload.created_by

    post games_url, params: { game: { name: "Forged", game_type: "chat", created_by: users(:owner).id } }
    assert_equal users(:player1).id, Game.find_by!(name: "Forged").created_by
  end

  # ─── State editor (development only) is for the host ───────────────────────

  test "only the host can read or write a game's state" do
    game = chat_game
    game.game_users.create!(user: users(:player1), character_name: "Ann")
    url = debug_state_game_url(id: game.uuid)

    log_in_as users(:player1)
    get url, headers: { "Accept" => "application/json" }
    assert_response :forbidden
    patch url, params: { state: { "cheat" => true } }, as: :json
    assert_response :forbidden
    assert_equal({}, game.reload.game_state)

    log_in_as users(:owner)
    patch url, params: { state: { "turn_count" => 3, "rooms" => [{ "a" => nil }] } }, as: :json
    assert_response :ok
    get url
    assert_equal({ "turn_count" => 3, "rooms" => [{ "a" => nil }] }, response.parsed_body["state"])
  end

  test "the state editor refuses a state that is not an object" do
    game = chat_game
    log_in_as users(:owner)

    patch debug_state_game_url(id: game.uuid), params: { state: "oops" }, as: :json

    assert_response :bad_request
  end

  test "only the host sees the state editor button" do
    game = chat_game
    game.game_users.create!(user: users(:player1), character_name: "Ann")

    log_in_as users(:player1)
    get game_url(id: game.uuid)
    assert_select "[data-controller=game-state-debugger]", false

    log_in_as users(:owner)
    get game_url(id: game.uuid)
    assert_select "[data-controller=game-state-debugger]"
  end

  # ─── CSP headers include Google Fonts allowlist ────────────────────────────

  test "CSP header allows Google Fonts" do
    log_in_as users(:owner)

    get tavern_url
    csp = response.headers["Content-Security-Policy"]

    assert_includes csp, "fonts.googleapis.com"
    assert_includes csp, "fonts.gstatic.com"
    assert_includes csp, "'self'"
    assert_includes csp, "object-src 'none'"
  end

  # ─── Session fixation prevention ───────────────────────────────────────────

  test "session ID changes on login" do
    get root_url
    cookie_before = cookies[Rails.application.config.session_options[:key]]

    post sessions_url, params: { username: users(:owner).username, password: "testpassword" }
    cookie_after = cookies[Rails.application.config.session_options[:key]]

    assert_not_equal cookie_before, cookie_after, "Session cookie should change after login"
  end

  # ─── Token expiration ─────────────────────────────────────────────────────

  test "expired tokens are not considered active" do
    token = SetupToken.create!
    token.update_column(:expires_at, 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations

    assert_not token.reload.active?
    assert_empty SetupToken.active.where(id: token.id)
  end

  test "valid tokens are active" do
    token = SetupToken.create!

    assert token.active?
    assert_includes SetupToken.active, token
  end

  private

    def chat_game
      Game.create!(name: "Chat #{SecureRandom.hex(4)}", game_type: "chat", status: "open", max_players: 4,
                   created_by: users(:owner).id)
    end
end
