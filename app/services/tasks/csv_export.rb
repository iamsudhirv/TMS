require "csv"

module Tasks
  class CsvExport
    HEADERS = %w[Key Title Project Type Status Priority Category Assignees Labels Reporter Start Due Hours\ required Created Pull\ requests].freeze

    def self.call(scope) = new(scope).call

    def initialize(scope) = @scope = scope

    def call
      CSV.generate do |csv|
        csv << HEADERS
        @scope.includes(:project, :task_status, :task_category, :assignees, :labels, :reporter, :pull_requests).find_each do |t|
          csv << [ t.key, t.title, t.project.name, t.task_type, t.task_status.name, t.priority, t.task_category&.name,
                   t.assignees.map(&:full_name).join("; "), t.labels.map(&:name).join("; "), t.reporter.full_name,
                   t.start_date, t.due_date, t.hours_required, t.created_at.to_date, t.pull_requests.map(&:url).join("; ") ].map { |v| safe(v) }
        end
      end
    end

    private

    # Prevents spreadsheet formula injection from user-entered text.
    def safe(value)
      text = value.to_s
      text.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : value
    end
  end
end
