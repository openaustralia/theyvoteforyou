# frozen_string_literal: true

require "open-uri"

class HomeController < ApplicationController
  def index
    @current_members = Member.current.order("last_name")
  end

  def about; end

  def search
    @current_members = Member.current.map { |m| m.name.downcase }
    @mps = []
    @people = []
    @states = []
    @divisions = []

    if params[:query] =~ /^\d{4}$/
      @postcode = params[:query]

      api_key = Rails.configuration.x.openaustralia_api_key.presence ||
                raise("OpenAustralia API key is missing; configure OPENAUSTRALIA_API_KEY or credentials")
      query = URI.encode_www_form(output: "js", key: api_key, postcode: @postcode)
      json_response = URI.open("https://www.openaustralia.org.au/api/getDivisions?#{query}").read
      # Temporary work around for https://github.com/openaustralia/openaustralia/issues/502
      json_response = "{\"error\":\"Unknown postcode\"}" if json_response == "{\"error\":\"Unknown postcode\"}{}"
      electorates = JSON.parse(json_response)

      if electorates.respond_to?("has_key?") && electorates.key?("error")
        @postcode_error = electorates["error"]
        return
      end

      @mps = Member.current.in_house("representatives").where(constituency: electorates.pluck("name"))
                   .includes(person: { members: :member_info }).order(:constituency)
      @states = StateOrTerritory.for_postcode(@postcode)
    elsif params[:button] == "hero_search" && params[:query].present? && @current_members.include?(params[:query].downcase)
      redirect_to view_context.member_path_simple(Member.with_name(params[:query]).first)
    elsif params[:query].present?
      @states = [StateOrTerritory.in_search(params[:query])].compact
      # TODO: For the time being just limit search results to 10 at most for each of people, divisions and policies.
      # Ideally in future for each section if there's more results we would have a "more" link which would
      # link to a paginated results for everything in that section
      @people = search_people(params[:query], except: @states.flat_map(&:current_senators).map(&:person))
      @divisions = Division.search params[:query], limit: 10, includes: %i[wiki_motions whips division_info]
      @policies = Policy.search params[:query], limit: 10, where: (policy(Policy).drafts? ? {} : { private: "published" })
    end
  end

  def history
    @history = visible_versions.where("created_at > ?", 1.week.ago) +
               WikiMotion.where("created_at > ?", 1.week.ago)
    @history.sort_by! { |v| -v.created_at.to_i }
  end

  def error404
    render_error :not_found
  end

  def error500
    render_error :internal_server_error
  end

  private

  # The error pages are only HTML. Looking for one in the format of, say, a missing .jpg raises, which turns the 404
  # into a 500 and writes a backtrace to the log for every request.
  def render_error(status)
    request.format&.html? ? render(status: status) : head(status)
  end

  # People are indexed once for each time they were elected or changed party, so one person can match several times.
  # Asking for more than are shown leaves enough once the repeats are dropped.
  def search_people(query, except:)
    members = Member.search(query, boost_where: { left_reason: "still_in_office" }, limit: 50,
                                   includes: { person: { members: :member_info } })
    (members.map(&:person).uniq - except).first(10)
  end
end
