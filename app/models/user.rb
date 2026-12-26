# frozen_string_literal: true

# == Schema Information
#
# Table name: users
#
#  id                           :bigint           not null, primary key
#  admin                        :boolean          default(FALSE), not null
#  api_key                      :string(255)
#  confirmation_sent_at         :datetime
#  confirmation_token           :string(255)
#  confirmed_at                 :datetime
#  current_sign_in_at           :datetime
#  current_sign_in_ip           :string(255)
#  disposable_email_detected_at :datetime
#  email                        :string(255)
#  encrypted_password           :string(255)      default(""), not null
#  last_sign_in_at              :datetime
#  last_sign_in_ip              :string(255)
#  name                         :string(255)      not null
#  remember_created_at          :datetime
#  reset_password_sent_at       :datetime
#  reset_password_token         :string(255)
#  sign_in_count                :integer          default(0), not null
#  staff                        :boolean          default(FALSE), not null
#  unconfirmed_email            :string(255)
#  created_at                   :datetime
#  updated_at                   :datetime
#
# Indexes
#
#  index_users_on_api_key               (api_key) UNIQUE
#  index_users_on_confirmation_token    (confirmation_token) UNIQUE
#  index_users_on_reset_password_token  (reset_password_token) UNIQUE
#
class User < ApplicationRecord
  API_KEY_LENGTH = 20

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable and :omniauthable
  # TODO: Re-enable :async when upgraded Devise to 4.x and Rails to 5.x
  # devise :database_authenticatable, :registerable, :confirmable,
  #        :recoverable, :rememberable, :trackable, :validatable, :async
  devise :database_authenticatable, :registerable, :confirmable,
         :recoverable, :rememberable, :trackable, :validatable

  # If we're ever in a situation where a user has edited policies
  # but needs to be deleted then we will need to change the dependent
  # options here
  has_many :wiki_motions, dependent: :restrict_with_exception
  has_many :policies, dependent: :restrict_with_exception
  has_many :watches, dependent: :destroy
  has_many :daily_api_usages, dependent: :delete_all

  validates :name, presence: true
  # Only when the address is new or changing, so someone already at a disposable domain can still edit their account.
  validate :email_domain_is_not_disposable, if: -> { will_save_change_to_email? && email.present? }

  def password_required?
    name != User.system_name && (!persisted? || !password.nil? || !password_confirmation.nil?)
  end

  def email_required?
    name != User.system_name
  end

  # Confirming an address and completing a password reset both prove the mailbox receives mail, so they lift a
  # suppression and the person's subscriptions resume.
  def after_confirmation
    EmailSuppression.lift!(email)
  end

  def reset_password(new_password, new_password_confirmation)
    super.tap { |saved| EmailSuppression.lift!(email) if saved }
  end

  def api_key
    if self[:api_key]
      self[:api_key]
    else
      api_key = User.random_api_key
      update(api_key: api_key)
      api_key
    end
  end

  # Authorises the one-click unsubscribe address in policy update emails, so no login is needed. The purpose scope means
  # it can't be used for anything else. https://api.rubyonrails.org/classes/ActiveRecord/SignedId.html
  def unsubscribe_token
    signed_id(purpose: :unsubscribe_all)
  end

  def self.from_unsubscribe_token(token)
    find_signed(token, purpose: :unsubscribe_all)
  end

  def email_suppression
    EmailSuppression.active.find_by(address: email)
  end

  def watched_policy_ids
    watches.where(watchable_type: "Policy").collect(&:watchable_id)
  end

  def watched_policies
    Policy.where(id: watched_policy_ids)
  end

  def unwatched_policies
    Policy.where.not(id: watched_policy_ids)
  end

  def watching?(object)
    !!watches.find_by(watchable_type: object.class.to_s, watchable_id: object.id)
  end

  def toggle_policy_watch(policy)
    watch = policy.watches.find_by(user: self)
    if watch
      watch.destroy!
    else
      policy.watches.create!(user: self)
    end
  end

  # versions - The policy edits to include, for leaving out any the reader can't see
  def recent_changes(size, versions: PaperTrail::Version.all)
    changes = versions.order(created_at: :desc).where(whodunnit: self).limit(size) +
              WikiMotion.order(created_at: :desc).where(user: self).limit(size)
    changes.sort_by { |v| -v.created_at.to_i }.take(size)
  end

  def self.system_name
    "system"
  end

  # System user - used when updating divisions from a rake task
  def self.system
    find_or_create_by!(name: system_name)
  end

  def self.random_api_key
    Digest::MD5.base64digest(rand.to_s + Time.zone.now.to_s)[0...API_KEY_LENGTH]
  end

  # Send all devise emails in the background
  # See https://github.com/heartcombo/devise#activejob-integration
  def send_devise_notification(notification, *)
    devise_mailer.send(notification, self, *).deliver_later
  end

  private

  # Only the domain is ever sent to UserCheck, never the address. See ADR 0009. A lookup that cannot be made gives no
  # verdict, so it never rejects anyone. Text that Devise has already rejected as an address is not looked up, and
  # without an "@" there is no domain, so what was typed must not be sent on as if it were one.
  def email_domain_is_not_disposable
    return if errors.include?(:email)

    _local_part, at_sign, domain = email.rpartition("@")
    return if at_sign.empty?

    return unless UserCheck.lookup(domain)&.fetch(:disposable)

    errors.add(:email, :disposable, contact_email: Rails.configuration.contact_email)
  end
end
