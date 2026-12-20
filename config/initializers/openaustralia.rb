# frozen_string_literal: true

# The OpenAustralia API key the postcode search uses. Development can set OPENAUSTRALIA_API_KEY, in .envrc for example.
Rails.application.config.x.openaustralia_api_key ||=
  ENV.fetch("OPENAUSTRALIA_API_KEY", nil) || Rails.application.credentials.dig(:openaustralia, :api_key)
