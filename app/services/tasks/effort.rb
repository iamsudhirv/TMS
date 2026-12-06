module Tasks
  # One ticket's Development + QA + verification effort: estimates (hours required / QA hours required), actual hours from the work log by
  # phase, variance and each person's contribution. Reassigning never loses effort — it is read from the logged entries.
  class Effort
    Phase = Struct.new(:key, :label, :people, :estimate_hours, :actual_hours, keyword_init: true) do
      def variance_hours = estimate_hours.nil? ? nil : (actual_hours - estimate_hours).round(2)
    end
    Result = Struct.new(:dev, :qa, :verify, :contributions, keyword_init: true) do
      def estimate_hours = [ dev.estimate_hours, qa.estimate_hours ].compact.then { |v| v.empty? ? nil : v.sum }
      # Every hour logged on the ticket, verification included.
      def actual_hours = (dev.actual_hours + qa.actual_hours + verify.actual_hours).round(2)
      # Dev and QA have estimates; the reporter's verification time is tracked but not estimated, so it stays out of the variance.
      def variance_hours = estimate_hours.nil? ? nil : (dev.actual_hours + qa.actual_hours - estimate_hours).round(2)
      def over_estimate? = variance_hours.to_f.positive?
    end

    def self.call(...) = new(...).call

    def initialize(task:, entries: nil)
      @task = task
      @entries = entries || TimeEntry.finished.where(task_id: task.id)
    end

    def call
      minutes = @entries.group(:phase, :user_id).sum(:minutes)
      users = User.where(id: minutes.keys.map(&:last)).index_by(&:id)
      by_phase = Hash.new(0)
      contributions = minutes.map do |(phase, user_id), m|
        by_phase[phase] += m
        { phase: phase, user: users[user_id], hours: hours(m) }
      end.sort_by { |c| [ c[:phase], -c[:hours] ] }

      Result.new(
        dev: Phase.new(key: "dev", label: "Development", people: @task.assignees.to_a, estimate_hours: decimal(@task.hours_required), actual_hours: hours(by_phase["dev"])),
        qa: Phase.new(key: "qa", label: "QA", people: [ @task.qa_assignee ].compact, estimate_hours: decimal(@task.qa_hours_required), actual_hours: hours(by_phase["qa"])),
        verify: Phase.new(key: "verify", label: "Verification", people: [ @task.reporter ], estimate_hours: nil, actual_hours: hours(by_phase["verify"])),
        contributions: contributions
      )
    end

    private

    def hours(minutes) = (minutes / 60.0).round(2)

    def decimal(value) = value&.to_f
  end
end
