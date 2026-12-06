require "net/http"
require "json"

module Fonts
  # Confirms a font really exists on Google Fonts before we add it, and finds the weight axis it supports.
  # Only ever talks to fonts.googleapis.com, and the name is restricted to letters/digits/spaces, so nothing user-controlled reaches the URL host.
  class GoogleCatalog
    Result = Struct.new(:ok, :name, :google_family, :error, keyword_init: true)

    HOST = "fonts.googleapis.com".freeze
    USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36".freeze
    # Variable weight range first, then fixed weights, then "whatever the family offers" (single-weight display fonts).
    AXES = [ "wght@400..700", "wght@400;500;600;700", nil ].freeze

    CATALOG_URL = "https://fonts.google.com/metadata/fonts".freeze
    CATALOG_TTL = 24.hours
    CATALOG_LOCK = Mutex.new

    class Unavailable < StandardError; end

    class << self
      attr_writer :fetcher # (url) -> body String, or nil when Google answers with an error. Swapped in tests.
      attr_writer :catalog_fetcher # () -> [{name:, category:, popularity:}], swapped in tests.

      # Search Google's font catalog (≈2,000 families, cached for a day). Prefix matches first, then word starts, then anywhere; popular fonts first.
      def search(query, limit: 12)
        q = query.to_s.strip.downcase
        return [] if q.length < 2

        catalog.filter_map do |font|
          name = font[:name].downcase
          score = if name == q then 0 elsif name.start_with?(q) then 1 elsif name.split.any? { |w| w.start_with?(q) } then 2 elsif name.include?(q) then 3 end
          [ score, font[:popularity].to_i, font ] if score
        end.sort_by { |score, popularity, _| [ score, popularity ] }.first(limit).map(&:last)
      end

      # The catalog's spelling of a font name (case-insensitive), or nil. Raises Unavailable when the catalog can't be loaded.
      def canonical_name(name)
        wanted = name.to_s.strip.squeeze(" ").downcase
        catalog.find { |font| font[:name].downcase == wanted }&.fetch(:name)
      end

      def catalog
        CATALOG_LOCK.synchronize do
          if @catalog.nil? || Time.current - @catalog_loaded_at > CATALOG_TTL
            @catalog = (@catalog_fetcher || method(:http_catalog)).call
            @catalog_loaded_at = Time.current
          end
          @catalog
        end
      rescue StandardError => e
        raise e if e.is_a?(Unavailable)

        raise Unavailable, e.message
      end

      def reset_catalog! = CATALOG_LOCK.synchronize { @catalog = nil; @catalog_fetcher = nil }

      def http_catalog
        uri = URI.parse(CATALOG_URL)
        body = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 20) do |http|
          response = http.get(uri.request_uri, "User-Agent" => USER_AGENT)
          response.is_a?(Net::HTTPSuccess) ? response.body : raise(Unavailable, "catalog answered #{response.code}")
        end
        families = JSON.parse(body.sub(/\A\)\]\}'\s*/, "")).fetch("familyMetadataList")
        families.map { |f| { name: f["family"], category: f["category"], popularity: f["popularity"] } }.select { |f| f[:name].to_s.match?(CustomFont::NAME_FORMAT) }
      end

      def fetcher = @fetcher ||= method(:http_fetch)

      def verify(name) = new(name).call

      def http_fetch(url)
        uri = URI.parse(url)
        Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 4, read_timeout: 6) do |http|
          response = http.get(uri.request_uri, "User-Agent" => USER_AGENT)
          response.is_a?(Net::HTTPSuccess) ? response.body : nil
        end
      end
    end

    def initialize(name) = @name = name.to_s.strip.squeeze(" ")

    def call
      return failure("Enter the font's name exactly as it appears on Google Fonts (letters, numbers and spaces).") unless @name.match?(CustomFont::NAME_FORMAT)

      canonicalize_with_catalog

      encoded = @name.tr(" ", "+")
      AXES.each do |axis|
        family = axis ? "#{encoded}:#{axis}" : encoded
        body = self.class.fetcher.call("https://#{HOST}/css2?family=#{family}&display=swap")
        return Result.new(ok: true, name: @name, google_family: family) if body&.include?("@font-face") && body.match?(/font-family:\s*['"]#{Regexp.escape(@name)}['"]/i)
      end
      failure("“#{@name}” wasn't found on Google Fonts. Check the spelling against fonts.google.com.")
    rescue Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, Net::OpenTimeout, Net::ReadTimeout
      failure("Couldn't reach Google Fonts to check “#{@name}”. Try again in a moment.")
    end

    private

    # Use Google's own spelling/capitalisation when the catalog is reachable; otherwise just probe with what was typed.
    def canonicalize_with_catalog
      exact = self.class.canonical_name(@name)
      @name = exact if exact
    rescue Unavailable
      nil
    end

    def failure(message) = Result.new(ok: false, error: message)
  end
end
