module TimesheetsHelper
  # 125 -> "2h 05m", 45 -> "45m", 0 -> "0m"
  def format_duration(minutes)
    minutes = minutes.to_i
    hours, mins = minutes.divmod(60)
    return "#{mins}m" if hours.zero?

    format("%dh %02dm", hours, mins)
  end

  # "30 Nov – 06 Dec 2026" (year only once, month only once when it is shared)
  def week_range_label(week_start)
    week_end = week_start + 6
    from = week_start.strftime(week_start.year == week_end.year ? "%d %b" : "%d %b %Y")
    "#{from} – #{week_end.strftime('%d %b %Y')}"
  end
end
