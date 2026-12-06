module Reports
  # A manager's scorecard for each team member, built only from ticket data: what was assigned, what got finished, how
  # on-time and how clean it was. The score (0–100) maps to a rating (1–5), a recommendation and an indicative increment.
  # It is an input to a promotion conversation, not a verdict: it cannot see mentoring, code quality or collaboration.
  class Performance
    MIN_TICKETS = 3 # fewer tickets than this and there is not enough to judge
    HOLD_STATUS = /hold|block|wait/i
    WEIGHTS = { delivery: 35, on_time: 25, quality: 20, estimates: 10, ownership: 10 }.freeze
    MAX_INCREMENT = 20.0

    Band = Struct.new(:key, :label, :stars, keyword_init: true)
    BANDS = [
      [ 85, Band.new(key: "outstanding", label: "Outstanding", stars: 5) ],
      [ 70, Band.new(key: "strong", label: "Strong", stars: 4) ],
      [ 55, Band.new(key: "solid", label: "Meets expectations", stars: 3) ],
      [ 40, Band.new(key: "improve", label: "Needs improvement", stars: 2) ],
      [ 0, Band.new(key: "risk", label: "At risk", stars: 1) ]
    ].freeze

    Member = Struct.new(:user, :assigned, :done, :in_progress, :pending, :on_hold, :overdue, :reworked, :hours_logged, :finish_rate, :on_time_rate,
                        :avg_days, :estimate_accuracy, :components, :score, :band, :verdict, :verdict_label, :increment, :strengths, :concerns, keyword_init: true) do
      def rated? = !score.nil?
      def open_count = in_progress + pending + on_hold
    end

    VERDICTS = {
      "promote" => "Recommend for promotion", "consider" => "Consider for next cycle", "maintain" => "Meets expectations",
      "improve" => "Needs improvement", "risk" => "At risk: review now", "unrated" => "Not enough tickets to rate"
    }.freeze

    def self.call(...) = new(...).call

    def initialize(tasks:, entries:, from:, to:, members:, today: Date.current)
      @tasks = tasks
      @entries = entries
      @from = from.beginning_of_day
      @to = to.end_of_day
      @members = members
      @today = today
    end

    def call
      rows = ticket_rows.group_by(&:first)
      reworked_ids = rework_task_ids(rows.values.flatten(1).map { |r| r[1] }.uniq)
      logged = @entries.finished.where(started_at: @from..@to).group(:user_id).sum(:minutes)
      actual = dev_minutes(rows.values.flatten(1).select { |r| done?(r) }.map { |r| r[1] }.uniq)

      members = @members.map { |user| build(user, rows.fetch(user.id, []), reworked_ids, logged.fetch(user.id, 0), actual) }
      rated = members.select(&:rated?)
      { members: members.sort_by { |m| [ m.rated? ? 0 : 1, -m.score.to_i, m.user.full_name.downcase ] },
        median_score: median(rated.map(&:score)), rated: rated.size, from: @from.to_date, to: @to.to_date }
    end

    private

    # [user_id, task_id, completed_at, due_date, created_at, hours_required, status category, status name] for every ticket that
    # was alive in the period: created by its end and not finished before its start.
    def ticket_rows
      @tasks.work_items.joins(:task_assignees, :task_status)
            .where(tasks: { created_at: ..@to }).where("tasks.completed_at IS NULL OR tasks.completed_at >= ?", @from)
            .pluck("task_assignees.user_id", "tasks.id", "tasks.completed_at", "tasks.due_date", "tasks.created_at", "tasks.hours_required", "task_statuses.category", "task_statuses.name")
    end

    def done?(row) = row[2].present? && row[2] <= @to

    def rework_task_ids(task_ids)
      return Set.new if task_ids.empty?

      ActivityLog.where(trackable_type: "Task", trackable_id: task_ids, action: %w[qa_sent_back verification_reopened], created_at: @from..@to).distinct.pluck(:trackable_id).to_set
    end

    def dev_minutes(done_ids)
      return {} if done_ids.empty?

      @entries.finished.where(task_id: done_ids, phase: "dev").group(:task_id, :user_id).sum(:minutes)
    end

    def build(user, tickets, reworked_ids, minutes, actual)
      done = tickets.select { |t| done?(t) }
      open = tickets - done
      hold = open.count { |t| t[7].to_s.match?(HOLD_STATUS) }
      in_progress = open.count { |t| t[6] == "in_progress" && !t[7].to_s.match?(HOLD_STATUS) }
      pending = open.count { |t| t[6] == "todo" && !t[7].to_s.match?(HOLD_STATUS) }
      overdue = open.count { |t| t[3] && t[3] < @today }
      with_due = done.select { |t| t[3] }
      on_time = with_due.count { |t| t[2].to_date <= t[3] }
      reworked = tickets.count { |t| reworked_ids.include?(t[1]) }

      member = Member.new(user: user, assigned: tickets.size, done: done.size, in_progress: in_progress, pending: pending, on_hold: hold, overdue: overdue,
                          reworked: reworked, hours_logged: (minutes / 60.0).round(2), strengths: [], concerns: [])
      member.finish_rate = pct(done.size, tickets.size)
      member.on_time_rate = with_due.any? ? pct(on_time, with_due.size) : nil
      member.avg_days = done.any? ? (done.sum { |t| t[2] - t[4] } / done.size / 86_400.0).round(1) : nil
      member.estimate_accuracy = estimate_accuracy(user.id, done, actual)
      score(member)
      member
    end

    # 100 when actual effort matches the estimate, falling as it drifts either way; tickets without an estimate or logged time are skipped.
    def estimate_accuracy(user_id, done, actual)
      scores = done.filter_map do |t|
        estimate = t[5].to_f
        spent = actual.fetch([ t[1], user_id ], 0) / 60.0
        next unless estimate.positive? && spent.positive?

        100 - [ (spent / estimate - 1).abs * 100, 100 ].min
      end
      scores.any? ? (scores.sum / scores.size).round : nil
    end

    def score(member)
      if member.assigned < MIN_TICKETS
        member.verdict = "unrated"
        member.verdict_label = VERDICTS["unrated"]
        member.concerns << "Only #{member.assigned} ticket#{'s' if member.assigned != 1} in this period" if member.assigned.positive?
        member.concerns << "No tickets in this period" if member.assigned.zero?
        return
      end

      member.components = {
        delivery: member.finish_rate,
        on_time: member.on_time_rate,
        quality: 100 - pct(member.reworked, member.assigned),
        estimates: member.estimate_accuracy,
        ownership: member.open_count.positive? ? 100 - pct(member.overdue, member.open_count) : 100
      }.compact
      weight = member.components.keys.sum { |k| WEIGHTS[k] }
      member.score = (member.components.sum { |k, v| v * WEIGHTS[k] } / weight.to_f).round
      member.band = BANDS.find { |min, _| member.score >= min }.last
      recommend(member)
      explain(member)
    end

    def recommend(member)
      steady = member.done >= 5 && (member.on_time_rate.nil? || member.on_time_rate >= 80) && member.overdue <= 1
      member.verdict = if member.score >= 85 && steady then "promote"
      elsif member.score >= 70 then "consider"
      elsif member.score >= 55 then "maintain"
      elsif member.score >= 40 then "improve"
      else "risk"
      end
      member.verdict_label = VERDICTS[member.verdict]
      raw = ((member.score - 50) / 50.0 * MAX_INCREMENT).clamp(0, MAX_INCREMENT)
      raw = [ raw, 5 ].min if (member.on_time_rate && member.on_time_rate < 60) || pct(member.reworked, member.assigned) > 30 # reliability caps the reward
      member.increment = (raw * 2).round / 2.0
    end

    def explain(member)
      member.strengths << "Finished #{member.finish_rate}% of assigned tickets (#{member.done} of #{member.assigned})" if member.finish_rate >= 70
      member.strengths << "#{member.on_time_rate}% of finished tickets were on time" if member.on_time_rate && member.on_time_rate >= 80
      member.strengths << "Only #{member.reworked} of #{member.assigned} tickets were sent back" if member.reworked.zero? || pct(member.reworked, member.assigned) <= 10
      member.strengths << "Estimates were close to the real effort (#{member.estimate_accuracy}% accurate)" if member.estimate_accuracy && member.estimate_accuracy >= 80
      member.concerns << "Finished only #{member.finish_rate}% of assigned tickets" if member.finish_rate < 50
      member.concerns << "#{member.overdue} open ticket#{'s' if member.overdue != 1} past due date" if member.overdue.positive?
      member.concerns << "Only #{member.on_time_rate}% of finished tickets were on time" if member.on_time_rate && member.on_time_rate < 70
      member.concerns << "#{pct(member.reworked, member.assigned)}% of tickets were sent back by QA or the reporter" if pct(member.reworked, member.assigned) > 20
      member.concerns << "#{member.on_hold} ticket#{'s' if member.on_hold != 1} on hold" if member.on_hold.positive?
      member.concerns << "Estimates are off by #{100 - member.estimate_accuracy}% on average" if member.estimate_accuracy && member.estimate_accuracy < 60
    end

    def pct(part, whole) = whole.to_i.zero? ? 0 : (part * 100.0 / whole).round

    def median(values)
      return nil if values.empty?

      sorted = values.sort
      mid = sorted.size / 2
      sorted.size.odd? ? sorted[mid] : ((sorted[mid - 1] + sorted[mid]) / 2.0).round
    end
  end
end
