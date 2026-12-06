require "csv"

module Reports
  # The performance scorecard as a spreadsheet: one row per member, the same numbers as the page.
  class PerformanceCsv
    HEADERS = [ "Member", "Assigned", "Done", "In progress", "Pending", "On hold", "Overdue", "Sent back", "Finish rate %", "On-time %", "Avg days to finish",
                "Estimate accuracy %", "Hours logged", "Score", "Rating", "Recommendation", "Suggested increment %", "Strengths", "Concerns" ].freeze

    def self.call(performance) = new(performance).call

    def initialize(performance) = @performance = performance

    def call
      CSV.generate do |csv|
        csv << HEADERS
        @performance[:members].each do |m|
          csv << [ m.user.full_name, m.assigned, m.done, m.in_progress, m.pending, m.on_hold, m.overdue, m.reworked, m.finish_rate, m.on_time_rate, m.avg_days,
                   m.estimate_accuracy, m.hours_logged, m.score, m.band&.label, m.verdict_label, (m.increment if m.rated?), m.strengths.join("; "), m.concerns.join("; ") ].map { |v| safe(v) }
        end
      end
    end

    private

    # Spreadsheet programs run text that starts with = + - @ as a formula.
    def safe(value)
      text = value.to_s
      text.match?(/\A[=+\-@\t\r]/) && !value.is_a?(Numeric) ? "'#{text}" : value
    end
  end
end
