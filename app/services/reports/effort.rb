module Reports
  # Development + QA effort over a period: totals (team), per employee, per project and the tickets whose actual effort
  # went past the estimate. "Tickets in the period" are those with time logged in it; their actuals are lifetime so the
  # estimate-vs-actual comparison is fair. `entries` and `tasks` are already policy-scoped by the caller.
  class Effort
    Row = Struct.new(:label, :dev_hours, :qa_hours, :verify_hours, keyword_init: true) { def total_hours = (dev_hours + qa_hours + verify_hours.to_f).round(2) }
    Over = Struct.new(:task, :estimate_hours, :actual_hours, :dev_hours, :qa_hours, keyword_init: true) { def variance_hours = (actual_hours - estimate_hours).round(2) }

    def self.call(...) = new(...).call

    def initialize(entries:, tasks:, from:, to:, ticket_ids: nil, members: nil)
      @scope_entries = entries.finished
      # With ticket_ids (a sprint) the numbers are those tickets' whole effort, whenever it was logged.
      @entries = ticket_ids ? @scope_entries.where(task_id: ticket_ids) : @scope_entries.where(started_at: from.beginning_of_day..to.end_of_day)
      @tasks = tasks
      @fixed_ticket_ids = ticket_ids
      @members = members
      @from = from
      @to = to
    end

    def call
      in_period = @entries.group(:user_id, :phase).sum(:minutes)
      ticket_ids = @fixed_ticket_ids || @entries.distinct.pluck(:task_id)
      lifetime = lifetime_minutes(ticket_ids)
      tickets = @tasks.where(id: ticket_ids).includes(:project).to_a

      {
        from: @from, to: @to,
        tickets: tickets.size,
        estimate_hours: tickets.sum { |t| estimate(t) }.round(2),
        dev_hours: hours(in_period.sum { |(_, phase), m| phase == "dev" ? m : 0 }),
        qa_hours: hours(in_period.sum { |(_, phase), m| phase == "qa" ? m : 0 }),
        verify_hours: hours(in_period.sum { |(_, phase), m| phase == "verify" ? m : 0 }),
        daily: daily,
        by_user: by_user(in_period),
        by_project: by_project,
        over_estimate: over_estimate(tickets, lifetime),
        without_estimate: tickets.count { |t| estimate(t).zero? }
      }
    end

    private

    def hours(minutes) = (minutes / 60.0).round(2)

    # Hours per day and phase across the period, a zero for every day nobody logged, for the trend chart.
    def daily
      days = (@from.to_date..@to.to_date).first(366)
      per = @entries.group(Arel.sql("DATE(time_entries.started_at)"), :phase).sum(:minutes)
      series = ->(phase) { days.map { |d| hours(per.fetch([ d, phase ], 0)) } }
      { labels: days.map { |d| d.strftime("%d %b") }, dev: series.call("dev"), qa: series.call("qa"), verify: series.call("verify") }
    end

    def estimate(task) = task.hours_required.to_f + task.qa_hours_required.to_f

    def lifetime_minutes(ticket_ids)
      @scope_entries.where(task_id: ticket_ids).group(:task_id, :phase).sum(:minutes)
    end

    # Everyone who logged time, plus every given member even if they logged none (a row of zeros), busiest first.
    def by_user(in_period)
      ids = (in_period.keys.map(&:first) + Array(@members).map(&:id)).uniq
      names = User.where(id: ids).index_by(&:id)
      ids.map do |uid|
        Row.new(label: names[uid]&.full_name || "Former member", dev_hours: hours(in_period.fetch([ uid, "dev" ], 0)), qa_hours: hours(in_period.fetch([ uid, "qa" ], 0)), verify_hours: hours(in_period.fetch([ uid, "verify" ], 0)))
      end.sort_by { |r| [ -r.total_hours, r.label.downcase ] }
    end

    def by_project
      per = @entries.group(:project_id, :phase).sum(:minutes)
      names = Project.where(id: per.keys.map(&:first)).pluck(:id, :name).to_h
      per.keys.map(&:first).uniq.map do |pid|
        Row.new(label: names[pid] || "Unknown", dev_hours: hours(per.fetch([ pid, "dev" ], 0)), qa_hours: hours(per.fetch([ pid, "qa" ], 0)), verify_hours: hours(per.fetch([ pid, "verify" ], 0)))
      end.sort_by { |r| -r.total_hours }
    end

    def over_estimate(tickets, lifetime)
      tickets.filter_map do |task|
        est = estimate(task)
        next unless est.positive?

        dev = hours(lifetime.fetch([ task.id, "dev" ], 0))
        qa = hours(lifetime.fetch([ task.id, "qa" ], 0))
        Over.new(task: task, estimate_hours: est.round(2), actual_hours: (dev + qa).round(2), dev_hours: dev, qa_hours: qa) if dev + qa > est
      end.sort_by { |o| -o.variance_hours }.first(25)
    end
  end
end
