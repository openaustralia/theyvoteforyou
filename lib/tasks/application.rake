# frozen_string_literal: true

require Rails.root.join("app/helpers/path_helper")

# Cron schedules are defined in the OAF infrastructure repo (ansible role
# roles/internal/theyvoteforyou) - that's the source of truth. The same
# Ansible role wraps the cron entries in `sentry monitor run`, which reports
# the check-ins to Sentry's cron monitors, so nothing in here needs to.
namespace :application do
  namespace :cache do
    desc "Update all the caches"
    task all: %i[whip member division policy_distances people_distances]

    desc "Update all the caches, excluding people_distances (as they take ages)"
    task all_except_people_distances: %i[whip member division policy_distances]

    desc "Rebuilds the whole cache of agreement between people"
    task people_distances: :environment do
      people = Person.all
      progressbar = ProgressBar.create(title: "Updating people distance cache", total: people.count, format: "%t: |%B| %E %a")
      people.find_each do |person|
        PeopleDistance.update_person(person)
        progressbar.increment
      end
    end

    desc "Update cache of guessed whips"
    task whip: :environment do
      puts "Updating cache of guessed whips..."
      Whip.update_all!
    end

    desc "Update cache of member attendance, rebellions, etc"
    task member: :whip do
      puts "Updating member cache..."
      MemberInfo.update_all!
    end

    desc "Update cache of division attendance, rebellions, etc"
    task division: :whip do
      puts "Updating division cache..."
      DivisionInfo.update_all!
    end

    desc "Update cache of policy distances"
    task policy_distances: :environment do
      policies = Policy.all
      progressbar = ProgressBar.create(title: "Updating policy distance cache", total: policies.count, format: "%t: |%B| %E %a")
      policies.find_each do |policy|
        policy.calculate_person_distances!
        progressbar.increment
      end
    end

    desc "Rebuild daily API usage counts from api_statistics, a day at a time (FROM=2026-10-23 or FROM=2026-10)"
    task daily_api_usage: :environment do
      $stdout.sync = true # each day's line shows straight away, even under nohup
      from = ENV.fetch("FROM", nil)
      first = if from
                Date.strptime(from.length == 7 ? "#{from}-01" : from, "%Y-%m-%d")
              else
                ApiStatistic.minimum(:created_at)&.utc&.to_date
              end
      next puts "No API requests logged" if first.nil?

      # Paced like ApiLog::Upload, so the counting never takes more than about half of maindb
      pacer = ApiLog::Pacer.new(gap: 0.5)
      (first..Time.current.utc.to_date).each do |date|
        waited = pacer.waited
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        rebuilt = pacer.call { DailyApiUsage.rebuild_day(date) }
        seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        puts "#{date}: #{rebuilt.calls} #{'call'.pluralize(rebuilt.calls)} from #{rebuilt.keys} " \
             "#{'key'.pluralize(rebuilt.keys)} in #{seconds.round(1)}s " \
             "(#{(pacer.waited - waited).round(1)}s of it pausing)"
      end
    end

    # See https://github.com/openaustralia/theyvoteforyou/issues/1478 for an explanation of how
    # an incorrect member can be attached to a vote, the effect it has and how this fixes it.
    desc "Fix member attached to votes"
    task member_vote_fix: :environment do
      Vote.includes(:division, :member).find_each do |vote|
        if vote.division.nil?
          puts "WARNING: Vote #{vote.id} points to non-existent division"
          next
        end
        unless vote.member.could_have_voted_in_division?(vote.division)
          puts "Vote #{vote.id} has an incorrect member. Fixing"
          # Find the member who could have voted on this division
          vote.member = vote.member.person.member_in_division(vote.division)
          if vote.member.nil?
            puts "WARNING: Couldn't find a member to fix vote #{vote.id} with division #{vote.division_id}. vote = #{vote.inspect}"
            next
          end
          vote.save!
        end
      end
    end
  end

  namespace :cron do
    desc "Run this every night. Mirrors portraits and generates screenshots"
    task nightly: :environment do
      task("application:portraits:mirror").invoke
      task("application:cards:all").invoke
    end
  end

  namespace :email_suppressions do
    desc "Lift the active suppression on an email address, so alert emails go to it again"
    task :lift, [:address] => :environment do |_task, args|
      abort "Usage: rake application:email_suppressions:lift[address]" if args[:address].blank?

      puts "Lifted #{EmailSuppression.lift!(args[:address])} suppression(s)"
    end
  end

  namespace :email_suppressions do
    desc "Suppress addresses that Postal already hard-failed, from a CSV export. Prints counts only"
    task :import, [:path] => :environment do |_task, args|
      abort "Usage: rake application:email_suppressions:import[path/to/export.csv]" unless args[:path] && File.exist?(args[:path])

      begin
        result = EmailSuppressionImport.call(args[:path])
      rescue EmailSuppressionImport::MissingColumns => e
        abort e.message
      end
      result.to_h.each { |outcome, count| puts "#{outcome.to_s.humanize}: #{count}" }
    end
  end

  namespace :portraits do
    desc "Download each person's portrait so it is served from this site rather than hot-linked"
    task mirror: :environment do
      PortraitMirror.run
    end
  end

  namespace :users do
    desc "Mark accounts at disposable email domains for review. Dry run unless DRYRUN=0; LIMIT=n caps the domains " \
         "looked up. See docs/disposable-email-domains.md"
    task tag_disposable_email: :environment do
      DisposableAccounts.tag_accounts
    end
  end

  namespace :load do
    desc "Reloads members, offices and electorates from XML files and updates people images"
    task members: %i[environment set_logger_to_stdout] do
      DataLoader::Electorates.load!
      DataLoader::Members.load!
      # This fixes up members attached to votes
      task("application:cache:member_vote_fix").invoke
      # Offices need to be loaded after new people/members
      DataLoader::Offices.load!
      DataLoader::People.load_missing_images!
    end

    desc "Load divisions from XML for a specified date"
    task :divisions, %i[from_date to_date] => %i[environment set_logger_to_stdout] do |_t, args|
      if args[:to_date]
        DataLoader::Debates.load!(Date.parse(args[:from_date]), Date.parse(args[:to_date]))
      else
        DataLoader::Debates.load!(Date.parse(args[:from_date]))
      end
    end

    desc "Refetch divisions held as proof or of unknown status. Reports only; APPLY=1 to reload. FROM=, TO=, HOUSE= narrow it"
    task non_final_divisions: %i[environment set_logger_to_stdout] do
      house = ENV.fetch("HOUSE", nil).presence
      from = ENV.fetch("FROM", nil).presence
      to = ENV.fetch("TO", nil).presence
      abort "HOUSE must be one of #{House.australian.join(', ')}" if house && !House.valid?(house)

      DataLoader::NonFinalRefresh.new(
        apply: ENV.true?("APPLY"),
        from: from && Date.parse(from),
        to: to && Date.parse(to),
        house: house
      ).run
    end

    desc "Reload members, offices and electorates - load yesterday's divisions - update caches"
    task daily: :environment do
      # Get yesterday's system date to avoid Rails UTC timezone
      yesterday = Time.zone.now.yesterday.to_date.to_s

      task("application:load:members").invoke
      task("application:load:divisions").invoke(yesterday)
      task("application:cache:all").invoke
    end

    desc "Load Popolo data from a URL"
    task :popolo, [:url] => %i[environment set_logger_to_stdout] do |_t, args|
      DataLoader::Popolo.load!(args[:url])
    end
  end

  namespace :seed do
    desc " WARNING deletes data: Create db/seed.rb sample data to make the life of the developer a joyous one"
    task create: :environment do
      FileUtils.rm_rf("db/seeds.rb")
      Rake::Task["db:reset"].invoke
      Rake::Task["application:load:members"].invoke
      # Just load divisions from 13 Feb 2014
      Rake::Task["application:load:divisions"].invoke("2014-02-13")
      # Let's prune the members down to two in each house
      puts "Pruning (or should I say culling?) members..."
      members = Member.in_house("senate").current_on(Time.zone.today).limit(2) +
                Member.in_house("representatives").current_on(Time.zone.today).limit(2)
      Member.find_each { |member| member.destroy unless members.include?(member) }
      Rake::Task["application:cache:all"].invoke
      # TODO: This doesn't yet create policy information nor edited motion text
      # Keep these users in step with the top of db/seeds.rb
      File.write("db/seeds.rb", <<~RUBY)
        # frozen_string_literal: true

        brenda = User.create!(email: "brenda@oaf.org.au", name: "Brenda Wallace", password: "foofoofoo", confirmed_at: Time.zone.now)
        User.create!(email: "ian@oaf.org.au", name: "Ian", password: "foofoofoo", confirmed_at: Time.zone.now)
        PaperTrail.request.whodunnit = brenda.id
      RUBY
      [Division, DivisionInfo, Electorate, Member, PeopleDistance, MemberInfo, Office, Person, Policy, PolicyDivision, PolicyPersonDistance, Vote, Whip].each do |records|
        SeedDump.dump(records.all, file: "db/seeds.rb", append: true, exclude: %i[created_at updated_at])
      end
    end
  end

  namespace :config do
    task dev: :environment do
      %w[
        config/database.yml
      ].each do |target|
        source = "#{target}.example"
        if Rails.root.join(target).exist?
          puts "#{target} already exists."
        else
          FileUtils.cp(
            Rails.root.join(source),
            Rails.root.join(target)
          )
          puts "#{source} => #{target}"
        end
      end
    end
  end

  task set_logger_to_stdout: :environment do
    Rails.logger = ActiveSupport::Logger.new($stdout)
    Rails.logger.level = 1
  end

  namespace :links_valid do
    desc "Checks the validity of links in division summary"
    task divisions: :environment do
      include PathHelper
      include Rails.application.routes.url_helpers

      # Checks if URL goes to a working web page by doing an actual web requests
      # Caches results so multiple requests don't get made to the same URL
      def broken_url?(url)
        @broken ||= {}
        @broken[url] = broken_url_no_caching?(url) unless @broken.key?(url)
        @broken[url]
      end

      def broken_url_no_caching?(url)
        begin
          result = HTTParty.get(url)
        rescue StandardError
          return true
        end
        # Anything that is not a 200 we consider broken
        # Redirects are handled by HTTParty so they can be ignored here
        result.code != 200
      end

      Division.find_each do |division|
        broken_urls = []

        tags = Nokogiri::HTML.parse(division.formatted_motion_text).xpath("//a")
        tags.each do |tag|
          broken_urls << tag[:href] if broken_url?(tag[:href])
        end
        unless broken_urls.empty?
          # Horrible hack to get same host and protocol settings as used by the mailer
          puts "There are broken links in the description for division #{division_url_simple(division, ActionMailer::Base.default_url_options)}"
          broken_urls.each do |broken_url|
            puts "\t#{broken_url}"
          end
        end
      end
    end
  end

  namespace :cards do
    desc "Generate all social media sharing cards"
    task all: %i[policies people person_policies person_policies_category policies_category]

    desc "Generate social media cards for how people vote on particular policies"
    task person_policies: :environment do
      CardScreenshotter::PersonPolicies.run
    end

    desc "Generate social media cards for people"
    task people: :environment do
      CardScreenshotter::Members.run
    end

    desc "Generate social media cards for each category a member votes"
    task person_policies_category: :environment do
      CardScreenshotter::MemberPolicyCategory.run
    end

    desc "Generate social media cards for policies"
    task policies: :environment do
      CardScreenshotter::Policies.run
    end

    desc "Generate social media cards for each category on a policy"
    task policies_category: :environment do
      CardScreenshotter::PoliciesCategory.run
    end
  end
end
