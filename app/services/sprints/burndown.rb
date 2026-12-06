module Sprints
  # Remaining work (open tasks) at the end of each day of the sprint against the ideal straight line.
  # Uses the sprint's current work items and their completion dates, so tasks added mid-sprint count from day one.
  class Burndown
    MAX_DAYS = 120

    def self.call(...) = new(...).call

    def initialize(sprint:, today: Date.current)
      @sprint = sprint
      @today = today
    end

    def call
      days = (@sprint.start_date..[ @sprint.end_date, @sprint.start_date + MAX_DAYS ].min).to_a
      work = @sprint.tasks.work_items.joins(:task_status).pluck(:completed_at, "task_statuses.category")
      total = work.size
      last_actual = [ @today, @sprint.end_date ].min
      {
        labels: days.map { |d| d.strftime("%-d %b") },
        ideal: days.each_index.map { |i| days.size == 1 ? 0 : (total * (1 - i.to_f / (days.size - 1))).round(1) },
        actual: days.map { |d| d > last_actual ? nil : remaining_on(work, d) },
        total: total
      }
    end

    private

    def remaining_on(work, day)
      cutoff = day.in_time_zone.end_of_day
      work.count { |completed_at, category| category != "done" || completed_at.nil? || completed_at > cutoff }
    end
  end
end
