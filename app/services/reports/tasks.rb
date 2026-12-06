module Reports
  # Task analytics for a (policy-scoped) set of tasks. All numbers come from the database.
  class Tasks
    WEEKS = 8

    def self.call(...) = new(...).call

    def initialize(scope:, today: Date.current)
      @scope = scope
      @today = today
    end

    def call
      {
        total: @scope.count,
        open: @scope.open.count,
        done: @scope.done.count,
        overdue: @scope.overdue.count,
        average_days_to_complete: average_days_to_complete,
        by_status: by_status,
        by_priority: by_priority,
        by_assignee: by_assignee,
        by_type: @scope.group(:task_type).count.sort_by { |_, c| -c }.map { |name, count| { label: name.humanize, value: count } },
        weekly: weekly
      }
    end

    private

    def average_days_to_complete
      seconds = @scope.done.where.not(completed_at: nil).average(Arel.sql("EXTRACT(EPOCH FROM (tasks.completed_at - tasks.created_at))"))
      seconds && (seconds.to_f / 86_400).round(1)
    end

    def by_status
      counts = @scope.group(:task_status_id).count
      TaskStatus.ordered.map { |s| { label: s.name, value: counts.fetch(s.id, 0), color: s.color } }
    end

    def by_priority
      counts = @scope.group(:priority).count
      Task::PRIORITIES.map { |p| { label: p.humanize, value: counts.fetch(p, 0) } }
    end

    def by_assignee
      rows = TaskAssignee.where(task_id: @scope.open.select(:id)).group(:user_id).count.sort_by { |_, c| -c }.first(10)
      users = User.where(id: rows.map(&:first)).index_by(&:id)
      unassigned = @scope.open.where.not(id: TaskAssignee.select(:task_id)).count
      list = rows.map { |id, count| { label: users[id]&.full_name || "Unknown", value: count } }
      list << { label: "Unassigned", value: unassigned } if unassigned.positive?
      list
    end

    def weekly
      starts = (0...WEEKS).map { |i| @today.beginning_of_week - (WEEKS - 1 - i).weeks }
      range = starts.first.in_time_zone...(starts.last + 7).in_time_zone
      created = @scope.where(created_at: range).group(Arel.sql("DATE_TRUNC('week', tasks.created_at)")).count
      completed = @scope.where(completed_at: range).group(Arel.sql("DATE_TRUNC('week', tasks.completed_at)")).count
      key = ->(hash, date) { hash.find { |k, _| k.to_date == date }&.last || 0 }
      starts.map { |d| { label: d.strftime("%d %b"), created: key.call(created, d), completed: key.call(completed, d) } }
    end
  end
end
