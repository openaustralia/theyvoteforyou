# frozen_string_literal: true

module Api
  module V1
    class ApplicationController < ::ApplicationController
      before_action :require_key
      after_action :log_api_request

      private

      def require_key
        # A missing key, or one sent as key[]= or key[x]=, mustn't reach find_by as nil, an array or a hash
        # rstrip because the collation counts trailing spaces (ADR 0010)
        key = params[:key]
        @api_user = User.find_by(api_key: key.rstrip) if key.is_a?(String)
        return if @api_user

        error = "You need a valid api key. Sign up for an account on #{Rails.configuration.project_name} to get one."
        render json: { error: error }, status: :unauthorized
      end

      # The response is already rendered, so a failure here (e.g. a deadlock) is reported rather than turning it
      # into an error. Counting is separate, so a failure logging the call doesn't stop it being counted. Elasticsearch
      # is sent the saved row, so a call that couldn't be saved isn't sent either.
      def log_api_request
        report_failure { LogApiCallJob.log(ApiStatistic.log(request, user: @api_user)) }
        report_failure { DailyApiUsage.increment(user: @api_user) }
      end

      def report_failure
        yield
      rescue StandardError => e
        Sentry.capture_exception(e)
      end
    end
  end
end
