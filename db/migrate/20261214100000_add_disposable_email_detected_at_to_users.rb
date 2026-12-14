# frozen_string_literal: true

# When the backfill (DisposableAccounts) found that the account's email domain is a disposable email domain, so staff can
# review it. Nullable: null means not detected, which includes accounts nobody has checked yet. See ADR 0009.
class AddDisposableEmailDetectedAtToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :disposable_email_detected_at, :datetime
  end
end
