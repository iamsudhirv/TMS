module Gantt
  # Pure geometry for the project timeline. Positions are percentages of the timeline width, so the chart always fills
  # the page (SVG accepts percentage coordinates) while text keeps its normal size. Bars span start_date..due_date;
  # a task with only one of them is a one-day bar.
  class Layout
    ROW_HEIGHT = 34
    HEADER_HEIGHT = 44
    # Minimum pixels per day: the timeline stretches to fill the page, and scrolls sideways only when it needs more than that.
    SCALES = { "day" => 28, "week" => 12, "month" => 4 }.freeze
    MAX_DAYS = 730
    MIN_WIDTH_STEP = 200
    MAX_MIN_WIDTH_CLASS = 60

    Bar = Struct.new(:task, :row, :y, :x_pct, :width_pct, :progress_pct, :start_on, :end_on, keyword_init: true)
    Result = Struct.new(:bars, :unscheduled, :first_day, :last_day, :days, :height, :min_width_class, :today_pct, :months, :weeks, :links, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(tasks:, scale: "week", today: Date.current)
      @tasks = tasks
      @day_width = SCALES.fetch(scale, SCALES["week"])
      @today = today
    end

    def call
      scheduled, unscheduled = @tasks.partition { |t| t.start_date || t.due_date }
      first = (scheduled.map { |t| t.start_date || t.due_date }.min || @today) - 3
      last = [ (scheduled.map { |t| t.due_date || t.start_date }.max || @today) + 3, first + 14 ].max
      last = first + MAX_DAYS if (last - first) > MAX_DAYS
      @first = first
      @days = (last - first).to_i + 1

      bars = scheduled.each_with_index.map { |task, i| bar_for(task, i, last) }
      Result.new(
        bars: bars, unscheduled: unscheduled, first_day: first, last_day: last, days: @days,
        height: HEADER_HEIGHT + [ bars.size, 1 ].max * ROW_HEIGHT,
        min_width_class: [ (@days * @day_width / MIN_WIDTH_STEP.to_f).ceil, MAX_MIN_WIDTH_CLASS ].min,
        today_pct: (@today.between?(first, last) ? pct(@today) + 50.0 / @days : nil),
        months: months(first, last), weeks: weeks(first, last), links: links(bars.index_by { |b| b.task.id })
      )
    end

    private

    def pct(date) = ((date - @first).to_i * 100.0 / @days).round(4)

    def bar_for(task, index, last)
      start_on = [ task.start_date || task.due_date, @first ].max
      end_on = [ [ task.due_date || task.start_date, start_on ].max, last ].min
      width = (((end_on - start_on).to_i + 1) * 100.0 / @days).round(4)
      Bar.new(task: task, row: index, y: HEADER_HEIGHT + index * ROW_HEIGHT, x_pct: pct(start_on), width_pct: width,
              progress_pct: (width * task.progress / 100.0).round(4), start_on: start_on, end_on: end_on)
    end

    def months(first, last)
      (first.beginning_of_month..last).select { |d| d.day == 1 || d == first }.map { |d| { label: d.strftime("%b %Y"), x_pct: pct([ d, first ].max) } }
    end

    def weeks(first, last)
      (first..last).select { |d| d.wday == Date.current.beginning_of_week.wday }.map { |d| { label: d.day.to_s, x_pct: pct(d) } }
    end

    # L-shaped connector: along the blocker's row to where the dependent bar starts, then down to it (arrow at the end).
    def links(by_task)
      TaskDependency.where(task_id: by_task.keys, depends_on_id: by_task.keys).map do |dep|
        from = by_task[dep.depends_on_id]
        to = by_task[dep.task_id]
        mid = ROW_HEIGHT / 2
        { from: from.task.key, to: to.task.key, from_x_pct: (from.x_pct + from.width_pct).round(4), to_x_pct: to.x_pct, from_y: from.y + mid, to_y: to.y + 4 }
      end
    end
  end
end
