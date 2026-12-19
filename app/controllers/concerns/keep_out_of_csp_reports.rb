# frozen_string_literal: true

# For pages whose address holds a secret token. A CSP violation report includes the address of the page, so these pages
# don't ask browsers to send reports to Sentry. A report from the next page also includes its referrer, so these pages
# send only their origin as the referrer.
module KeepOutOfCspReports
  extend ActiveSupport::Concern

  included do
    content_security_policy { |policy| policy.directives.delete("report-uri") }
    before_action { response.set_header("Referrer-Policy", "strict-origin") }
  end
end
