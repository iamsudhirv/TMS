module Projects
  # Dashboard figures, always computed from the database for the projects the caller may see.
  class Stats
    def self.for_projects(scope) = new(scope).call

    def initialize(scope) = @scope = scope

    def call
      by_status = @scope.group(:status).count
      {
        total: by_status.values.sum,
        active: by_status.fetch("active", 0),
        completed: by_status.fetch("completed", 0),
        on_hold: by_status.fetch("on_hold", 0),
        overdue: @scope.open.where("due_date < ?", Date.current).count,
        average_completion: @scope.open.average(:completion_percentage)&.round || 0
      }
    end
  end
end
