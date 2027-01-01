# frozen_string_literal: true

require "mechanize"

module DataLoader
  # Loads divisions from the Hansard files OpenAustralia publishes.
  #
  # The directory listing is one file per sitting day per house. A house-day in
  # that list and not in the database is loaded. A stored day is downloaded
  # again when any of its divisions is proof or unknown, and otherwise only
  # when the listing timestamp is later than the divisions' updated_at. It is
  # written, all or nothing, only when the votes or proof changed and the
  # divisions are still the same ones.
  # See https://github.com/openaustralia/theyvoteforyou/issues/1820
  # and https://github.com/openaustralia/theyvoteforyou/issues/1793
  #
  # A file with no divisions, a final file that changes nothing, and a day we
  # refuse because it was renumbered or renamed, are remembered in Rails.cache
  # under their listing timestamps.
  # Production cache is memcached and can drop entries; a missing entry is
  # fetched again. Reloading finds a division by date, house and number, so its
  # id stays.
  class DailyDivisions
    FileEntry = Struct.new(:date, :stamp)

    def self.load!(from: nil, to: nil, dry_run: false)
      agent = Mechanize.new
      agent.max_history = 1
      new(agent, from, to, dry_run).load!
    end

    def initialize(agent, from, to, dry_run)
      @agent = agent
      @from = from
      @to = to
      @dry_run = dry_run
      @entities = HTMLEntities.new
      @fetched = 0
      @counts = Hash.new(0)
    end

    def load!
      @updated_at = Division.group(:house, :date).maximum(:updated_at)
      @open = Division.where(proof: [nil, true]).distinct.pluck(:house, :date).to_set
      House.australian.each do |house|
        published_files(house).each { |file| consider(house, file) }
      end
      summary = "load: #{@counts[:load]}, unchanged: #{@counts[:unchanged]}, unsafe: #{@counts[:unsafe]}"
      Rails.logger.info(@dry_run ? "dry run #{summary}" : summary)
      @fetched
    end

    private

    def consider(house, file)
      return if @from && file.date < @from
      return if @to && file.date > @to
      return note(house, file, :unchanged) if fresh_copy?(house, file)

      document = Debates.fetch_xml_document(house, file.date, agent: @agent)
      @fetched += 1
      return note(house, file, :unchanged) unless document

      debates = DebatesXml.new(document, house)
      if debates.divisions.empty?
        remember(house, file)
        return note(house, file, :unchanged)
      end

      stored = Division.where(house: house, date: file.date).includes(votes: :member).to_a
      outcome = { load: :load, same: :unchanged, unsafe: :unsafe }.fetch(decision(stored, debates))
      remember(house, file) if outcome == :unsafe || (outcome == :unchanged && debates.proof == false)
      Debates.load!(file.date, only_house: house, document: document) if outcome == :load && !@dry_run
      note(house, file, outcome)
    end

    # Proof and unknown days are stale even when updated_at is newer than the
    # file. A cached stamp means we already checked this version of the file and
    # have nothing to load from it.
    def fresh_copy?(house, file)
      return true if Rails.cache.read(checked_key(house, file.date)) == file.stamp
      return false if @open.include?([house, file.date])

      latest = @updated_at[[house, file.date]]
      return false unless latest

      parsed = Time.zone.parse(file.stamp)
      parsed.present? && parsed <= latest
    end

    def remember(house, file)
      Rails.cache.write(checked_key(house, file.date), file.stamp) unless @dry_run
    end

    def note(house, file, outcome)
      @counts[outcome] += 1
      phrase = @dry_run ? { load: "would load", unchanged: "unchanged", unsafe: "refuse as unsafe" }.fetch(outcome) : outcome.to_s
      Rails.logger.info "#{house} #{file.date}: #{phrase}"
    end

    def decision(stored, debates)
      xml_divisions = debates.divisions
      return :load if stored.empty?

      by_number = xml_divisions.index_by { |division| division.number.to_i }
      return :unsafe if by_number.size != xml_divisions.size
      return :unsafe if stored.any? { |division| mismatched?(division, by_number[division.number], xml_divisions) }

      changed = by_number.keys.sort != stored.map(&:number).sort ||
                stored.any? { |division| changed?(division, by_number.fetch(division.number), debates.proof) }
      changed ? :load : :same
    end

    # division[:name] is the imported name. division.name is the wiki title when one exists.
    def mismatched?(division, xml_division, xml_divisions)
      problem = if xml_division.nil? || comparable(division[:name]) != comparable(xml_division.name)
                  "missing or renamed"
                elsif !identified?(division, xml_division, xml_divisions)
                  "one of several with the same title, and can't be told apart from them"
                end
      return false unless problem

      Rails.logger.warn "Not reloading #{division.house} #{division.date}: division #{division.number} is #{problem} in the XML, so the day was left unchanged"
      true
    end

    # Several divisions in a day can share a title, so the title and number alone
    # don't show that two of them haven't swapped numbers. The time, motion or votes
    # must also match, and match no other division with that title.
    def identified?(division, xml_division, xml_divisions)
      namesakes = xml_divisions.select { |other| comparable(other.name) == comparable(xml_division.name) }
      return true if namesakes.one?

      { clock_time: division.clock_time, motion: division[:motion], votes: votes_of(division) }.any? do |attribute, value|
        value.present? && xml_division.public_send(attribute) == value &&
          namesakes.one? { |other| other.public_send(attribute) == value }
      end
    end

    def changed?(division, xml_division, proof)
      division.proof != proof || votes_of(division) != xml_division.votes
    end

    def votes_of(division)
      division.votes.to_h { |vote| [vote.member.gid, [vote.vote, vote.teller]] }
    end

    def comparable(text)
      @entities.decode(text.to_s).squish.downcase
    end

    def checked_key(house, date)
      "hansard_checked/#{house}/#{date.iso8601}"
    end

    def published_files(house)
      page = Nokogiri::HTML(@agent.get(index_url(house)).body)
      page.css("a").filter_map do |link|
        href = link[:href].to_s
        next unless href.match?(/\A\d{4}-\d{2}-\d{2}\.xml\z/)

        stamp = link.next.to_s[/\d{4}-\d{2}-\d{2} \d{2}:\d{2}/]
        FileEntry.new(Date.iso8601(href[0, 10]), stamp) if stamp
      end
    end

    def index_url(house)
      "#{Rails.configuration.xml_data_base_url}scrapedxml/#{house}_debates/"
    end
  end
end
