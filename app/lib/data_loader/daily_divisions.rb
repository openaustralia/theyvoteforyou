# frozen_string_literal: true

require "mechanize"

module DataLoader
  # Loads divisions from the Hansard files OpenAustralia publishes.
  #
  # The directory listing is one file per sitting day per house. A house-day in
  # that list and not in the database is loaded. A day already stored is
  # downloaded again only when the listing timestamp is later than the
  # divisions' updated_at, and written only when the votes or proof changed and
  # the divisions are still the same ones.
  # See https://github.com/openaustralia/theyvoteforyou/issues/1820
  # and https://github.com/openaustralia/theyvoteforyou/issues/1793
  #
  # A file with no divisions is remembered in Rails.cache under its listing
  # timestamp. Production cache is memcached and can drop entries; a missing
  # entry is fetched again. Reloading finds a division by date, house and
  # number, so its id stays. A day whose numbers or imported names no longer
  # line up is not written.
  class DailyDivisions
    FileEntry = Struct.new(:date, :stamp)

    def self.load!(from: nil, to: nil)
      agent = Mechanize.new
      agent.max_history = 1
      new(agent, from, to).load!
    end

    def initialize(agent, from, to)
      @agent = agent
      @from = from
      @to = to
      @entities = HTMLEntities.new
      @fetched = 0
    end

    def load!
      @updated_at = Division.group(:house, :date).maximum(:updated_at)
      House.australian.each do |house|
        published_files(house).each { |file| consider(house, file) }
      end
      @fetched
    end

    private

    def consider(house, file)
      return if @from && file.date < @from
      return if @to && file.date > @to
      return if fresh_copy?(house, file)

      document = Debates.fetch_xml_document(house, file.date, agent: @agent)
      @fetched += 1
      return unless document

      debates = DebatesXml.new(document, house)
      if debates.divisions.empty?
        Rails.cache.write(empty_key(house, file.date), file.stamp)
        return
      end

      stored = Division.where(house: house, date: file.date).includes(votes: :member).to_a
      Debates.load!(file.date, only_house: house, document: document) if decision(stored, debates) == :load
    end

    def fresh_copy?(house, file)
      latest = @updated_at[[house, file.date]]
      if latest
        parsed = Time.zone.parse(file.stamp)
        parsed.present? && parsed <= latest
      else
        Rails.cache.read(empty_key(house, file.date)) == file.stamp
      end
    end

    def decision(stored, debates)
      xml_divisions = debates.divisions
      return :load if stored.empty?

      by_number = xml_divisions.index_by { |division| division.number.to_i }
      return :unsafe if by_number.size != xml_divisions.size
      return :unsafe if stored.any? { |division| mismatched?(division, by_number[division.number]) }

      changed = by_number.keys.sort != stored.map(&:number).sort ||
                stored.any? { |division| changed?(division, by_number.fetch(division.number), debates.proof) }
      changed ? :load : :same
    end

    # division[:name] is the imported name. division.name is the wiki title when one exists.
    def mismatched?(division, xml_division)
      return false if xml_division && comparable(division[:name]) == comparable(xml_division.name)

      Rails.logger.warn "Not reloading #{division.house} #{division.date}: division #{division.number} is missing or renamed in the XML, so the day was left unchanged"
      true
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

    def empty_key(house, date)
      "hansard_empty/#{house}/#{date.iso8601}"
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
