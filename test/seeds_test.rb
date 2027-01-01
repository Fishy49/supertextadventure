# frozen_string_literal: true

require "test_helper"

class SeedsTest < ActiveSupport::TestCase
  test "seeding loads every file in games/, and again after a file has changed" do
    files = Rails.root.glob("games/*.json").map { |file| JSON.parse(file.read) }.index_by { |data| data["meta"]["name"] }

    Rails.application.load_seed
    dragon = World.find_by!(name: OnboardingService::ONBOARDING_WORLD_NAME)
    dragon.update!(world_data: dragon.world_data.deep_merge("meta" => { "author" => "An older file" }))
    Rails.application.load_seed

    assert_equal files, World.where(name: files.keys).pluck(:name, :world_data).to_h
  end
end
