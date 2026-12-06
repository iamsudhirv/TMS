module Reports
  # Hours logged per person over the last N days for a policy-scoped set of time entries.
  class Hours
    def self.call(...) = new(...).call

    def initialize(scope:, days: 30, today: Date.current)
      @scope = scope
      @days = days
      @today = today
    end

    def call
      entries = @scope.finished.where(started_at: (@today - @days).in_time_zone..)
      minutes_by_user = entries.group(:user_id).sum(:minutes).sort_by { |_, m| -m }
      users = User.where(id: minutes_by_user.map(&:first)).index_by(&:id)
      {
        total_hours: (entries.sum(:minutes) / 60.0).round(1),
        by_user: minutes_by_user.first(10).map { |id, m| { label: users[id]&.full_name || "Unknown", value: (m / 60.0).round(1) } },
        by_project: by_project(entries)
      }
    end

    private

    def by_project(entries)
      rows = entries.group(:project_id).sum(:minutes).sort_by { |_, m| -m }.first(10)
      names = Project.where(id: rows.map(&:first)).pluck(:id, :name).to_h
      rows.map { |id, m| { label: names[id] || "Unknown", value: (m / 60.0).round(1) } }
    end
  end
end
