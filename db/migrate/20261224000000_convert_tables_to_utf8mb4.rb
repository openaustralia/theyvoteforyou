# frozen_string_literal: true

# See ADR 0010. Writes to each table are blocked while it converts.
class ConvertTablesToUtf8mb4 < ActiveRecord::Migration[8.1]
  CHARSET = "utf8mb4"
  COLLATION = "utf8mb4_0900_ai_ci"
  # Too big to rebuild until it has been trimmed (#1874)
  SKIPPED_TABLES = %w[api_statistics].freeze

  def up
    execute "ALTER DATABASE #{quote_table_name(current_database)} CHARACTER SET #{CHARSET} COLLATE #{COLLATION}"

    (tables - SKIPPED_TABLES).each do |table|
      next if table_options(table)[:collation] == COLLATION

      # Older tables are ROW_FORMAT=COMPACT, which can't index a utf8mb4 varchar(255)
      execute "ALTER TABLE #{quote_table_name(table)} ROW_FORMAT=DYNAMIC, " \
              "CONVERT TO CHARACTER SET #{CHARSET} COLLATE #{COLLATION}"
    end

    execute "UPDATE policies SET name = TRIM(name) WHERE name != TRIM(name)"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
