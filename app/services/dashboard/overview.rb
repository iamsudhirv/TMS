module Dashboard
  # Management figures for the dashboard / MIS export. Every number comes from the (already policy-scoped)
  # relations it is given, so people only ever see data they are allowed to see.
  class Overview
    AGING_BUCKETS = [ [ "1–7 days", 1..7 ], [ "8–14 days", 8..14 ], [ "15–30 days", 15..30 ], [ "30+ days", 31..Float::INFINITY ] ].freeze

    def self.call(...) = new(...).call

    def initialize(tasks:, projects:, entries:, user:, today: Date.current)
      @tasks = tasks
      @projects = projects
      @entries = entries
      @user = user
      @today = today
    end

    def call
      week = @today.beginning_of_week
      {
        kpis: kpis(week),
        mine: mine,
        by_status: Reports::Tasks.call(scope: @tasks, today: @today).slice(:by_status, :weekly),
        priority: priority_open,
        workload: workload,
        aging: aging,
        hours_by_day: hours_by_day,
        project_health: project_health,
        team: team,
        attention: @tasks.overdue.includes(:project, :task_status, assignees: :avatar_attachment).order(:due_date, :number).limit(8).to_a,
        upcoming: @tasks.open.where(due_date: @today..(@today + 7)).includes(:project, :task_status, assignees: :avatar_attachment).order(:due_date, :number).limit(8).to_a
      }
    end

    private

    def kpis(week)
      open_count = @tasks.open.count
      overdue = @tasks.overdue.count
      done_this = @tasks.done.where(completed_at: week.in_time_zone..).count
      done_last = @tasks.done.where(completed_at: (week - 7).in_time_zone...week.in_time_zone).count
      recent_done = @tasks.done.where(completed_at: (@today - 30).in_time_zone..)
      with_due = recent_done.where.not(due_date: nil)
      cycle = recent_done.average(Arel.sql("EXTRACT(EPOCH FROM (tasks.completed_at - tasks.created_at))"))
      minutes_week = @entries.finished.where(started_at: week.in_time_zone..).sum(:minutes)
      minutes_last = @entries.finished.where(started_at: (week - 7).in_time_zone...week.in_time_zone).sum(:minutes)
      {
        open: open_count, overdue: overdue, overdue_share: open_count.zero? ? 0 : (overdue * 100.0 / open_count).round,
        done_this_week: done_this, done_last_week: done_last,
        cycle_days: cycle && (cycle.to_f / 86_400).round(1),
        on_time_rate: with_due.none? ? nil : (with_due.where("tasks.completed_at::date <= tasks.due_date").count * 100.0 / with_due.count).round,
        hours_this_week: (minutes_week / 60.0).round(1), hours_last_week: (minutes_last / 60.0).round(1),
        active_projects: @projects.where(status: "active").count, total_projects: @projects.count, members: Membership.active.count
      }
    end

    def mine
      assigned = @tasks.where(id: TaskAssignee.where(user_id: @user.id).select(:task_id))
      { open: assigned.open.count, overdue: assigned.overdue.count, due_soon: assigned.open.where(due_date: @today..(@today + 7)).count }
    end

    def priority_open
      counts = @tasks.open.group(:priority).count
      Task::PRIORITIES.map { |p| { label: p.humanize, value: counts.fetch(p, 0), key: p } }
    end

    def workload
      rows = TaskAssignee.where(task_id: @tasks.open.select(:id)).group(:user_id).count.sort_by { |_, c| -c }.first(10)
      users = User.where(id: rows.map(&:first)).index_by(&:id)
      rows.map { |id, count| { label: users[id]&.full_name || "Unknown", value: count } }
    end

    def aging
      due_dates = @tasks.overdue.pluck(:due_date)
      AGING_BUCKETS.map do |label, range|
        { label: label, value: due_dates.count { |d| range.cover?((@today - d).to_i) } }
      end
    end

    def hours_by_day
      from = @today - 13
      sums = @entries.finished.where(started_at: from.in_time_zone..).group(Arel.sql("DATE(time_entries.started_at)")).sum(:minutes)
      (from..@today).map { |d| { label: d.strftime("%d %b"), value: ((sums[d] || 0) / 60.0).round(1) } }
    end

    # One row per open project with delivery health derived from its tasks.
    def project_health
      projects = @projects.open.includes({ project_manager: :avatar_attachment }).to_a
      ids = projects.map(&:id)
      totals = @tasks.where(project_id: ids).group(:project_id).count
      done = @tasks.done.where(project_id: ids).group(:project_id).count
      overdue = @tasks.overdue.where(project_id: ids).group(:project_id).count
      rows = projects.map do |project|
        total = totals.fetch(project.id, 0)
        late = overdue.fetch(project.id, 0)
        completed = done.fetch(project.id, 0)
        percent = total.zero? ? project.completion_percentage : (completed * 100.0 / total).round
        { project: project, total: total, done: completed, overdue: late, percent: percent, health: health(project, total, completed, late, percent) }
      end
      rows.sort_by { |r| [ -r[:overdue], r[:project].due_date || Date.new(9999), r[:project].name ] }.first(10)
    end

    def health(project, total, done, late, percent)
      return "empty" if total.zero?
      return "done" if done == total

      ratio = late.to_f / [ total - done, 1 ].max
      return "delayed" if (project.due_date && project.due_date < @today) || ratio > 0.3
      return "at_risk" if ratio > 0.1 || (project.due_date && project.due_date <= @today + 7 && percent < 70)

      "on_track"
    end

    def team
      open_ids = @tasks.open.select(:id)
      overdue_ids = @tasks.overdue.select(:id)
      done_ids = @tasks.done.where(completed_at: (@today - 30).in_time_zone..).select(:id)
      open = TaskAssignee.where(task_id: open_ids).group(:user_id).count
      late = TaskAssignee.where(task_id: overdue_ids).group(:user_id).count
      finished = TaskAssignee.where(task_id: done_ids).group(:user_id).count
      hours = @entries.finished.where(started_at: (@today - 30).in_time_zone..).group(:user_id).sum(:minutes)
      user_ids = (open.keys | finished.keys).sort_by { |id| -(open[id].to_i + finished[id].to_i) }.first(10)
      users = User.where(id: user_ids).includes(:avatar_attachment).index_by(&:id)
      user_ids.filter_map do |id|
        user = users[id] or next
        { user: user, open: open.fetch(id, 0), overdue: late.fetch(id, 0), done_30d: finished.fetch(id, 0), hours_30d: (hours.fetch(id, 0) / 60.0).round(1) }
      end
    end
  end
end
