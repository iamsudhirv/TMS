require "csv"

module Dashboard
  # The MIS report as one CSV file with labelled sections (KPIs, project health, team performance).
  class CsvExport
    def self.call(overview, organization:, generated_on: Date.current) = new(overview, organization, generated_on).call

    def initialize(overview, organization, generated_on)
      @o = overview
      @organization = organization
      @generated_on = generated_on
    end

    def call
      CSV.generate do |csv|
        csv << [ "Tasku MIS report", @organization.name, @generated_on.iso8601 ]
        csv << []
        csv << [ "KPIs" ]
        csv << %w[Metric Value]
        k = @o[:kpis]
        [ [ "Open tasks", k[:open] ], [ "Overdue tasks", k[:overdue] ], [ "Overdue share of open (%)", k[:overdue_share] ],
          [ "Completed this week", k[:done_this_week] ], [ "Completed last week", k[:done_last_week] ],
          [ "Average days to complete (30d)", k[:cycle_days] ], [ "On-time delivery (30d, %)", k[:on_time_rate] ],
          [ "Hours logged this week", k[:hours_this_week] ], [ "Active projects", k[:active_projects] ] ].each { |row| csv << row }
        csv << []
        csv << [ "Project health" ]
        csv << [ "Project", "Code", "Manager", "Due", "Tasks", "Done", "Overdue", "Completion %", "Health" ]
        @o[:project_health].each do |r|
          p = r[:project]
          csv << [ p.name, p.code, p.project_manager.full_name, p.due_date, r[:total], r[:done], r[:overdue], r[:percent], r[:health].humanize ].map { |v| safe(v) }
        end
        csv << []
        csv << [ "Team performance (last 30 days)" ]
        csv << [ "Person", "Open", "Overdue", "Completed (30d)", "Hours logged (30d)" ]
        @o[:team].each { |r| csv << [ r[:user].full_name, r[:open], r[:overdue], r[:done_30d], r[:hours_30d] ].map { |v| safe(v) } }
        csv << []
        csv << [ "Overdue tasks needing attention" ]
        csv << [ "Key", "Title", "Project", "Due", "Days overdue" ]
        @o[:attention].each { |t| csv << [ t.key, t.title, t.project.name, t.due_date, (@generated_on - t.due_date).to_i ].map { |v| safe(v) } }
      end
    end

    private

    def safe(value)
      text = value.to_s
      text.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : value
    end
  end
end
