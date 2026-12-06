module Tasks
  # What happened on a ticket in each role's stage (development, QA, verification): the time people logged and the hand-over steps,
  # oldest first, for the "log" popups on the lifecycle card. `entries` is already policy-scoped by the caller, so people only see
  # the time they are allowed to see.
  class PhaseLog
    Item = Struct.new(:at, :kind, :user, :title, :detail, :minutes, keyword_init: true)
    Stat = Struct.new(:label, :value, :hint, keyword_init: true)
    Result = Struct.new(:logs, :stats, keyword_init: true)

    EVENTS = {
      "created" => [ { phase: "dev", title: "Ticket created" } ],
      "estimate_set" => [ { phase: :by_values } ],
      "assigned_to_qa" => [ { phase: "dev", title: "Handed over to QA" }, { phase: "qa", title: "Received for testing" } ],
      "qa_reassigned" => [ { phase: "qa", title: "QA member changed" } ],
      "qa_approved" => [ { phase: "qa", title: "Approved in QA" }, { phase: "verify", title: "Handed to the reporter to verify" } ],
      "qa_sent_back" => [ { phase: "qa", title: "Sent back to development" }, { phase: "dev", title: "Sent back by QA" } ],
      "verified_closed" => [ { phase: "verify", title: "Verified and closed" } ],
      "verification_reopened" => [ { phase: "verify", title: "Reopened for development" }, { phase: "dev", title: "Reopened by the reporter" } ]
    }.freeze

    def self.call(...) = new(...).call

    def initialize(task:, entries:)
      @task = task
      @entries = entries
    end

    def call
      logs = { "dev" => [], "qa" => [], "verify" => [] }
      time_items(logs)
      event_items(logs)
      status_items(logs)
      pull_request_items(logs)
      logs = logs.transform_values { |items| items.sort_by { |i| [ i.at, i.kind == "event" ? 0 : 1 ] } }
      Result.new(logs: logs, stats: stats(logs))
    end

    private

    # "Moved to In Progress" and friends, read from the ticket's history; each lands in the stage it belongs to.
    def status_changes
      @status_changes ||= begin
        logs = ActivityLog.where(trackable_type: "Task", trackable_id: @task.id, action: "updated").includes(user: :avatar_attachment).order(:created_at, :id).select { |l| l.new_values.key?("task_status_id") }
        statuses = TaskStatus.where(id: logs.map { |l| l.new_values["task_status_id"] }).index_by(&:id)
        logs.filter_map { |l| (status = statuses[l.new_values["task_status_id"]]) && [ l, status ] }
      end
    end

    def stage_of(status)
      return "qa" if status.ready_for_qa?
      return "verify" if status.name.casecmp?(TaskStatus::VERIFICATION)

      "dev"
    end

    def status_items(logs)
      status_changes.each do |log, status|
        logs[stage_of(status)] << Item.new(at: log.created_at, kind: "event", user: log.user, title: "Moved to #{status.name}")
      end
    end

    def pull_request_items(logs)
      pull_requests.each do |pr|
        logs["dev"] << Item.new(at: pr.created_at, kind: "event", user: pr.added_by, title: "Pull request added", detail: pr.label)
      end
    end

    def pull_requests = @pull_requests ||= @task.pull_requests.includes(:added_by).order(:created_at, :id).to_a

    def time_items(logs)
      @entries.finished.where(task_id: @task.id).includes(user: :avatar_attachment).order(:started_at).each do |entry|
        (logs[entry.phase] || logs["dev"]) << Item.new(at: entry.started_at, kind: "time", user: entry.user, title: "Logged time", detail: [ entry.note.presence, entry.source == "timer" ? "timer" : nil ].compact.join(" · ").presence, minutes: entry.minutes)
      end
    end

    def event_items(logs)
      ActivityLog.where(trackable_type: "Task", trackable_id: @task.id, action: EVENTS.keys).includes(user: :avatar_attachment).order(:created_at, :id).each do |log|
        EVENTS.fetch(log.action).each do |rule|
          phase = rule[:phase] == :by_values ? estimate_phase(log) : rule[:phase]
          next unless phase

          logs[phase] << Item.new(at: log.created_at, kind: "event", user: log.user, title: rule[:title] || estimate_title(log), detail: detail(log))
        end
      end
    end

    def estimate_phase(log) = log.new_values["phase"].to_s.casecmp?("QA") ? "qa" : "dev"

    def estimate_title(log)
      from = log.previous_values["hours"]
      to = log.new_values["hours"]
      "Set the #{log.new_values['phase']} estimate: #{from ? "#{format_hours(from)} → " : ''}#{format_hours(to)}"
    end

    def format_hours(value) = "#{value.to_f.round(2).to_s.delete_suffix('.0')}h"

    def detail(log)
      values = log.new_values
      [ values["note"].presence, (values["qa"] ? "QA: #{values['qa']}" : nil), (values["next_owner"] ? "Now with #{values['next_owner']}" : nil) ].compact.join(" · ").presence
    end

    # ---- the numbers at the top of each popup -------------------------------------------------
    def stats(logs)
      { "dev" => dev_stats(logs["dev"]), "qa" => qa_stats(logs["qa"]), "verify" => verify_stats(logs["verify"]) }
    end

    def dev_stats(items)
      time = items.select { |i| i.kind == "time" }
      picked = pickup_at(time)
      first_pr = pull_requests.first
      handover = first_event(items, "Handed over to QA")
      end_at = handover&.at || @task.completed_at || Time.current
      [ Stat.new(label: "Picked up", value: picked ? stamp(picked[:at]) : (@task.task_status.category == "todo" && !handover ? "Not started yet" : "Not recorded"),
                 hint: picked ? "#{picked[:source]} · #{span(@task.created_at, picked[:at])} after creation" : (@task.task_status.category == "todo" && !handover ? nil : "no status move or time was logged")),
        Stat.new(label: "First PR", value: first_pr ? stamp(first_pr.created_at) : "No PR yet", hint: first_pr ? [ "by #{first_pr.added_by&.first_name}", picked ? "#{span(picked[:at], first_pr.created_at)} after pickup" : nil ].compact.join(" · ") : nil),
        Stat.new(label: "Handed to QA", value: handover ? stamp(handover.at) : "Not yet", hint: picked && handover ? "#{span(picked[:at], handover.at)} of development" : nil),
        time_stat(time), Stat.new(label: "Elapsed", value: picked ? span(picked[:at], end_at) : "—", hint: handover ? "pickup to QA hand-over" : "pickup to now"),
        Stat.new(label: "Sent back", value: count_events(items, "Sent back by QA", "Reopened by the reporter").to_s, hint: "times returned to development") ]
    end

    def qa_stats(items)
      time = items.select { |i| i.kind == "time" }
      received = items.select { |i| i.title == "Received for testing" }.last&.at
      started = time.first&.at
      decision = items.select { |i| i.title.in?([ "Approved in QA", "Sent back to development" ]) }.last
      [ Stat.new(label: "Received", value: received ? stamp(received) : "Not with QA yet", hint: nil),
        Stat.new(label: "Testing started", value: started ? stamp(started) : "—", hint: received && started ? "#{span(received, started)} after receiving" : nil),
        time_stat(time),
        Stat.new(label: "Decision", value: decision ? decision.title : "Pending", hint: decision ? [ stamp(decision.at), received ? "#{span(received, decision.at)} after receiving" : nil ].compact.join(" · ") : nil) ]
    end

    def verify_stats(items)
      time = items.select { |i| i.kind == "time" }
      handed = items.select { |i| i.title == "Handed to the reporter to verify" }.last&.at
      closed = first_event(items, "Verified and closed")
      [ Stat.new(label: "Handed to reporter", value: handed ? stamp(handed) : "Not yet", hint: nil),
        Stat.new(label: "Checking started", value: time.first ? stamp(time.first.at) : "—", hint: handed && time.first ? "#{span(handed, time.first.at)} after hand-over" : nil),
        time_stat(time),
        Stat.new(label: "Closed", value: closed ? stamp(closed.at) : "Open", hint: handed && closed ? "#{span(handed, closed.at)} after hand-over" : nil) ]
    end

    def time_stat(time)
      minutes = time.sum { |i| i.minutes.to_i }
      days = time.map { |i| i.at.in_time_zone.to_date }.uniq.size
      Stat.new(label: "Time logged", value: minutes_text(minutes), hint: time.any? ? "#{time.size} #{'entry'.pluralize(time.size)} on #{days} #{'day'.pluralize(days)} · avg #{minutes_text(minutes / days)} a day" : "nothing logged")
    end

    # When work really began: the first move into an in-progress column, or the first logged time, whichever came first.
    def pickup_at(time)
      moved = status_changes.find { |_, status| status.category == "in_progress" && stage_of(status) == "dev" }
      candidates = [ (moved && { at: moved.first.created_at, source: "moved to #{moved.last.name}" }), (time.first && { at: time.first.at, source: "first time logged" }) ].compact
      candidates.min_by { |c| c[:at] }
    end

    def first_event(items, title) = items.find { |i| i.kind == "event" && i.title == title }
    def count_events(items, *titles) = items.count { |i| i.kind == "event" && titles.include?(i.title) }
    def stamp(at) = at.in_time_zone.strftime("%d %b, %H:%M")

    def minutes_text(minutes)
      hours, mins = minutes.to_i.divmod(60)
      hours.zero? ? "#{mins}m" : "#{hours}h #{format('%02d', mins)}m"
    end

    def span(from, to)
      seconds = [ (to - from).to_i, 0 ].max
      days, rest = seconds.divmod(86_400)
      hours, rest = rest.divmod(3600)
      return "#{days}d #{hours}h" if days.positive?
      return "#{hours}h #{rest / 60}m" if hours.positive?

      "#{[ rest / 60, 1 ].max}m"
    end
  end
end
