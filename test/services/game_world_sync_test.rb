# frozen_string_literal: true

require "test_helper"

class GameWorldSyncTest < ActiveSupport::TestCase
  GOOD = {
    "meta" => { "name" => "Good World", "description" => "Fine.", "starting_room" => "a" },
    "rooms" => { "a" => { "name" => "A", "description" => "A.", "exits" => {} } }
  }.freeze

  test "a bad file is skipped and the good ones still load" do
    Dir.mktmpdir do |dir|
      write dir, "1_dangling_exit.json", with_name("Bad Exit", "rooms" => { "a" => { "name" => "A", "description" => "A.", "exits" => { "north" => "nowhere" } } })
      write dir, "2_items_is_text.json", with_name("Bad Items", "items" => "x")
      write dir, "3_list.json", []
      File.write(File.join(dir, "4_broken.json"), "{")
      write dir, "5_good.json", GOOD

      GameWorldSync.run(Pathname(dir))
    end

    assert_equal ["Good World"], World.where(name: ["Good World", "Bad Exit", "Bad Items"]).pluck(:name)
  end

  private

    def write(dir, file, world)
      File.write(File.join(dir, file), JSON.generate(world))
    end

    def with_name(name, sections)
      GOOD.merge("meta" => GOOD["meta"].merge("name" => name), **sections)
    end
end
