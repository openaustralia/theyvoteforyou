# frozen_string_literal: true

class AlertMailer < ApplicationMailer
  default from: "#{Rails.configuration.project_name} <#{Rails.configuration.contact_email}>"
  layout "email"
  helper PoliciesHelper, DivisionsHelper, PathHelper

  # Plausible reads these from the address of the page someone lands on, so we can see how many visits come from alerts.
  # They're the same for everyone, so they say nothing about who followed the link.
  LINK_TRACKING = { utm_source: "policy-alert", utm_medium: "email" }.freeze

  def policy_updated(policy, version, user)
    @policy = policy
    @version = version
    @user = user
    headers[MailKind::HEADER] = MailKind::ALERT
    # One-click unsubscribe (RFC 8058), so people can stop the mail from their inbox instead of reporting it as spam.
    headers["List-Unsubscribe"] = "<#{unsubscribe_url(token: user.unsubscribe_token)}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"

    # Every link in the body, including those made by helpers. Set after the unsubscribe address, which isn't a visit.
    self.default_url_options = default_url_options.merge(LINK_TRACKING)

    mail to: user.email, subject: render_to_string(partial: "policy_updated_subject", locals: { policy: @policy }).strip
  end
end
