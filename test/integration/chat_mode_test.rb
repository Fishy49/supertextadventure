# frozen_string_literal: true

require "test_helper"

# A chat game: people typing at a table, with a human host who tracks health.
class ChatModeTest < ActionDispatch::IntegrationTest
  TURBO = { "Accept" => "text/vnd.turbo-stream.html" }.freeze

  setup do
    @game = Game.create!(name: "Friday table", game_type: "chat", status: "open", max_players: 4,
                         created_by: users(:owner).id, enable_hp: true, starting_hp: 10)
    @seat = @game.game_users.create!(user: users(:player1), character_name: "Ann")
  end

  test "the host can hurt and heal a player and everyone sees it" do
    log_in_as users(:owner)
    change_health damage: 3
    assert_response :ok
    change_health heal: 2

    [users(:owner), users(:player1)].each do |user|
      log_in_as user
      get game_url(id: @game.uuid)
      assert_response :ok
      assert_match(/Ann.*took some damage.*Damaged by 3.*Ann.*was healed.*Healed by 2/m, page_text)
    end
  end

  test "the host speaks as the narrator and players as themselves" do
    log_in_as users(:owner)
    say @game, "The door creaks."
    log_in_as users(:player1)
    say @game, "I run."

    assert_equal [nil, @seat], @game.messages.oldest.map(&:game_user)
  end

  test "a roll shows up for dice of any size" do
    log_in_as users(:player1)
    ["/roll 1d20", "/roll 2d7-3", "/roll 1d100"].each { |text| say @game, text }

    get game_url(id: @game.uuid)

    assert_response :ok
    assert_equal 3, page_text.scan("Ann rolled some dice").size
    assert_match(/D7: \d D7: \d WITH MODIFIER: -3/, page_text)
  end

  test "health events saved before the fix still show" do
    @game.messages.create!(game_user_id: 0, event_type: "health_change",
                           event_data: { "previous_health" => 12, "game_user_id" => @seat.id })
    log_in_as users(:player1)

    get game_url(id: @game.uuid)

    assert_match(/Ann.*took some damage.*Damaged by 2/m, page_text)
  end

  # Chat mode is people and a host. Here the first thing that asks for the engine raises.
  test "a chat game is played from invite to messages without the classic engine" do
    World.create!(name: OnboardingService::ONBOARDING_WORLD_NAME, world_data: TestSupport::QaWorldData.data)
    no_engine = Module.new { def self.const_missing(name) = raise("The chat game asked for ClassicGame::#{name}") }

    stub_const(Object, :ClassicGame, no_engine) do
      assert_raises(RuntimeError) { ClassicGame::Engine }

      log_in_as users(:owner)
      post setup_tokens_url, headers: TURBO
      post games_url, params: { game: { name: "No engine", game_type: "chat", status: "open", max_players: 4,
                                        enable_hp: "1", starting_hp: 10, host_display_name: "The Host" } }
      game = Game.find_by!(name: "No engine")
      assert_redirected_to game_url(id: game.uuid)

      accept_invite SetupToken.last, as: "Bea"
      get tavern_url
      assert_includes page_text, "No engine"
      assert_empty User.find_by!(username: "Bea").hosted_games
      get game_lobby_url(id: game.uuid)
      patch join_game_url(id: game.uuid), params: { character_name: "Bea the Bold" }
      say game, "I knock."
      say game, "/roll 1d20"

      log_in_as users(:owner)
      say game, "Nobody answers."
      @seat = game.game_users.sole
      change_health damage: 3
      patch game_update_context_url(game_id: game.uuid), params: { game: { current_context: "A cold night" } },
                                                         headers: TURBO

      get game_url(id: game.uuid)
      assert_response :ok
      assert_match(/I knock.*Bea the Bold rolled some dice.*Nobody answers.*Damaged by 3/, page_text)
      assert_includes page_text, "A cold night"
      assert_equal 7, @seat.reload.current_health
    end
  end

  private

    def accept_invite(token, as:)
      get logout_url
      get user_activation_url(code: token.uuid)
      assert_response :ok
      account = { username: as, password: "testpassword", password_confirmation: "testpassword" }
      post users_url, params: { code: token.uuid, user: account }
      log_in_as User.find_by!(username: as)
    end

    def change_health(heal: "", damage: "")
      patch game_user_url(@seat), params: { game_user: { heal: heal, damage: damage, can_message: "true" } },
                                  headers: TURBO
    end

    def page_text
      response.parsed_body.text.squish
    end
end
