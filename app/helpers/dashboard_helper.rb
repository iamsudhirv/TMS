module DashboardHelper
  HEALTH = { "on_track" => [ "On track", "success" ], "at_risk" => [ "At risk", "warning" ], "delayed" => [ "Delayed", "danger" ],
             "done" => [ "Completed", "info" ], "empty" => [ "No tasks", "muted" ] }.freeze

  def health_badge(health)
    label, kind = HEALTH.fetch(health, [ health.humanize, "muted" ])
    tag.span(label, class: "badge-soft badge-soft-#{kind}")
  end

  # "▲ 3 vs last week" / "▼ 2 vs last week" / "no change"; `good` says whether going up is good news.
  def trend(current, previous, good: :up, unit: "")
    diff = (current - previous).round(1)
    return tag.span("no change vs last week", class: "kpi-trend flat") if diff.zero?

    up = diff.positive?
    tone = (up == (good == :up)) ? "good" : "bad"
    tag.span("#{up ? '▲' : '▼'} #{diff.abs}#{unit} vs last week", class: "kpi-trend #{tone}")
  end

  # Highcharts palette slot for a status colour name (matches the chips and status bars elsewhere).
  STATUS_COLOR_INDEX = { "indigo" => 0, "sky" => 9, "emerald" => 2, "amber" => 3, "violet" => 4, "rose" => 5, "orange" => 7, "slate" => 8 }.freeze

  def status_color_indexes(rows) = rows.map { |row| STATUS_COLOR_INDEX.fetch(row[:color].to_s, 8) }

  def days_overdue(task) = (Date.current - task.due_date).to_i
end
