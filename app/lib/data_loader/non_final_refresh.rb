# frozen_string_literal: true

module DataLoader
  # Refetches the sitting days whose divisions we hold as a proof Hansard, or as a copy of unknown
  # status (proof is null), so that the final Hansard replaces what we loaded earlier.
  # See https://github.com/openaustralia/theyvoteforyou/issues/1793
  #
  # It only reports what it would do unless it is created with apply: true. Each day is checked
  # before it is reloaded, and a day is left alone and reported for a person to review when
  #   - the XML no longer has a division we hold, or names it differently, which is how a
  #     renumbered day looks, and a reload would put votes on the wrong division; or
  #   - the XML votes for a member we don't have, which would stop the load part way through the day.
  #
  # It never sends email. TheyVoteForYou emails people when a policy division or wiki motion is saved
  # or a policy is edited, and the loader saves none of those. While it runs, any attempt to queue a
  # policy alert or an email raises an error and stops that day, and mail delivery is switched off.
  #
  # Reloading does not refresh the policy and people distance caches. Run
  # application:cache:policy_distances and application:cache:people_distances afterwards.
  class NonFinalRefresh
    # Raised if anything tries to queue an email while a refresh is running.
    class EmailBlocked < StandardError; end

    # Stands in for the job queue so nothing can be queued, instead of quietly queuing it.
    class BlockedQueueAdapter
      def enqueue(job)
        raise EmailBlocked, "#{job.class} was queued during a division refresh, which must not send email"
      end

      def enqueue_at(job, _timestamp)
        enqueue(job)
      end
    end

    EMAIL_JOBS = [AlertWatchesJob, ActionMailer::MailDeliveryJob].freeze

    DayResult = Struct.new(:house, :date, :outcome, :detail, :changed, keyword_init: true)

    # Runs the block with email switched off.
    def self.blocking_email
      adapters = EMAIL_JOBS.map(&:queue_adapter)
      deliveries = ActionMailer::Base.perform_deliveries
      EMAIL_JOBS.each { |job| job.queue_adapter = BlockedQueueAdapter.new }
      ActionMailer::Base.perform_deliveries = false
      yield
    ensure
      EMAIL_JOBS.zip(adapters) { |job, adapter| job.queue_adapter = adapter }
      ActionMailer::Base.perform_deliveries = deliveries
    end

    def initialize(apply: false, from: nil, to: nil, house: nil, pause: 0.2, out: $stdout)
      @apply = apply
      @from = from
      @to = to
      @house = house
      @pause = pause
      @out = out
      @agent = Mechanize.new
    end

    def run
      days = non_final_days
      @out.puts "#{@apply ? 'Refreshing' : 'Checking (no changes will be saved)'} #{days.size} house-days " \
                "with divisions that are proof or of unknown status"
      results = self.class.blocking_email do
        days.each_with_index.map do |(house, date), i|
          @out.puts "  #{house} #{date} (#{i + 1}/#{days.size})" if (i % 50).zero?
          refresh_day(house, date)
        end
      end
      report(results)
      results
    end

    private

    def non_final_days
      scope = Division.where(proof: [nil, true])
      scope = scope.where(house: @house) if @house
      scope = scope.where(date: (@from..@to)) if @from || @to
      scope.distinct.order(date: :desc, house: :asc).pluck(:house, :date)
    end

    def refresh_day(house, date)
      document = Debates.fetch_xml_document(house, date, agent: @agent)
      return result(house, date, :xml_missing) if document.nil?

      xml_divisions = DebatesXml.new(document, house).divisions.index_by { |d| d.number.to_i }
      stored = Division.where(house: house, date: date).order(:number).to_a

      problem = renumbering_problem(stored, xml_divisions) || unknown_members_problem(xml_divisions)
      return result(house, date, :needs_review, problem) if problem

      changed = changed_votes(stored, xml_divisions)
      return result(house, date, :would_reload, nil, changed) unless @apply

      Debates.load_document!(house, date, document)
      final = Division.where(house: house, date: date, proof: false).count == xml_divisions.size
      result(house, date, final ? :reloaded_final : :reloaded_not_final, nil, changed)
    rescue StandardError => e
      result(house, date, :error, "#{e.class}: #{e.message}"[0, 200])
    ensure
      sleep @pause
    end

    def result(house, date, outcome, detail = nil, changed = {})
      DayResult.new(house: house, date: date, outcome: outcome, detail: detail, changed: changed)
    end

    # A reload overwrites a division by its number, so a number that now means a different division
    # would put the votes, and any wiki text and policy links, on the wrong one.
    def renumbering_problem(stored, xml_divisions)
      stored.each do |division|
        xml_division = xml_divisions[division.number]
        return "stored division #{division.number} is not in the XML" if xml_division.nil?
        return "stored division #{division.number} is named differently in the XML" if comparable(xml_division.name) != comparable(division.name)
      end
      nil
    end

    def unknown_members_problem(xml_divisions)
      gids = xml_divisions.values.flat_map { |d| d.votes.keys }.uniq
      missing = gids - Member.where(gid: gids).pluck(:gid)
      "the XML has votes for members we don't have: #{missing.first(3).join(', ')}" if missing.any?
    end

    def comparable(name)
      CGI.unescapeHTML(name.to_s).squish.downcase
    end

    # How many members' votes differ between what we hold and the XML, by division number.
    def changed_votes(stored, xml_divisions)
      stored_votes = Vote.joins(:member).where(division_id: stored.map(&:id)).pluck(:division_id, "members.gid", :vote)
                         .group_by(&:first).transform_values { |rows| rows.to_h { |_id, gid, vote| [gid, vote] } }

      stored.each_with_object({}) do |division, changed|
        ours = stored_votes.fetch(division.id, {})
        theirs = xml_divisions.fetch(division.number).votes.transform_values(&:first)
        count = (ours.keys | theirs.keys).count { |gid| ours[gid] != theirs[gid] }
        changed[division.number] = count if count.positive?
      end
    end

    def report(results)
      results.each do |r|
        next if r.outcome != :xml_missing && r.detail.nil? && r.changed.empty?

        @out.puts "#{r.house} #{r.date}: #{describe(r)}"
      end
      @out.puts
      @out.puts(results.group_by(&:outcome).sort.map { |outcome, rs| "#{outcome}: #{rs.size}" })
      @out.puts "Days where votes change: #{results.count { |r| r.changed.any? }}"
      return unless @apply

      @out.puts "Still not final after reloading: #{results.count { |r| r.outcome == :reloaded_not_final }} days. " \
                "The XML itself is a proof or has no proof flag, so refresh it at OpenAustralia first."
      @out.puts "Now run application:cache:policy_distances and application:cache:people_distances."
    end

    def describe(result)
      return "no XML file, left alone" if result.outcome == :xml_missing
      return "#{result.outcome}, #{result.detail}" if result.detail

      divisions = result.changed.map { |number, count| "division #{number} (#{count} members)" }
      "#{result.outcome}, votes differ in #{divisions.join(', ')}"
    end
  end
end
