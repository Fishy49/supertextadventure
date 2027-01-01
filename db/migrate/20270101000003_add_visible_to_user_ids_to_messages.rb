# frozen_string_literal: true

# Who may read a message. Null means everyone in the game.
class AddVisibleToUserIdsToMessages < ActiveRecord::Migration[8.1]
  def change
    add_column :messages, :visible_to_user_ids, :bigint, array: true
  end
end
