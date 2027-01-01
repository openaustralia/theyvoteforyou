# frozen_string_literal: true

module Api
  module V1
    class PoliciesController < Api::V1::ApplicationController
      # Drafts are never included, even for a staff member's key, as the API can't warn whoever sees them next
      def index
        @policies = Policy.published.order(:id)
      end

      def show
        @policy = Policy.published.find(params[:id])
      end
    end
  end
end
