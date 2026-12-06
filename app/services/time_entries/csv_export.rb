require "csv"

module TimeEntries
  class CsvExport
    HEADERS = %w[Date Person Project Task Minutes Hours Phase Note Source].freeze

    def self.call(entries) = new(entries).call

    def initialize(entries) = @entries = entries

    def call
      CSV.generate do |csv|
        csv << HEADERS
        @entries.each do |e|
          csv << [ e.started_at.to_date, e.user.full_name, e.project.name, e.task.key, e.minutes, (e.minutes / 60.0).round(2), { "qa" => "QA", "verify" => "Verification" }.fetch(e.phase, "Development"), e.note, e.source ].map { |v| safe(v) }
        end
      end
    end

    private

    def safe(value)
      text = value.to_s
      text.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : value
    end
  end
end
