# frozen_string_literal: true

Rails.application.config.after_initialize do
  # Skip entirely when no database is reachable (asset precompile, image builds).
  begin
    next unless ActiveRecord::Base.connection_pool.with_connection { |conn| conn.table_exists?("worlds") }
  rescue ActiveRecord::NoDatabaseError, ActiveRecord::ConnectionNotEstablished
    next
  end

  GameWorldSync.run
end
