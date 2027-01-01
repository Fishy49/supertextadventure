# frozen_string_literal: true

require "test_helper"

class InvitesPageTest < ActionDispatch::IntegrationTest
  test "the page shows invites that are open, used and expired" do
    SetupToken.create!
    SetupToken.create!(user: users(:player1))
    SetupToken.create!(expires_at: Time.zone.local(2026, 1, 5))
    log_in_as users(:owner)

    get setup_tokens_url

    assert_response :ok
    assert_includes response.body, "Copy"
    assert_includes response.body, "Player1 The User"
    assert_includes response.body, "Expired unused on 01/05/2026"
  end
end
