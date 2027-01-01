# frozen_string_literal: true

# Nothing wrote these columns any more, or nothing read them.
class DropUnusedColumns < ActiveRecord::Migration[8.1]
  def change
    # A system message was hidden from everyone. It stays hidden: it is now for no one.
    reversible do |direction|
      direction.up { execute "UPDATE messages SET visible_to_user_ids = '{}' WHERE is_system_message" }
      direction.down { execute "UPDATE messages SET is_system_message = TRUE WHERE visible_to_user_ids = '{}'" }
    end

    change_table :messages, bulk: true do |t|
      t.remove :is_system_message, type: :boolean, default: false
      t.remove :sender_name, type: :string
    end
    change_table :games, bulk: true do |t|
      t.remove :opened_at, :closed_at, :host_active_at, type: :datetime
      t.remove :is_friends_only, type: :boolean
    end
    change_table :game_users, bulk: true do |t|
      t.remove :is_active, type: :boolean, default: true
      t.remove :character_description, type: :text
    end
  end
end
