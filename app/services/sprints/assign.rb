module Sprints
  # Puts top-level tasks (and, with them, all their subtasks) into a sprint or back into the backlog (sprint nil) in one go.
  # Plain SQL update on purpose: the caller has already authorised the tasks, and a sprint's membership can change for
  # hundreds of tasks without validating each one.
  class Assign
    def self.call(...) = new(...).call

    def initialize(tasks:, sprint:)
      @tasks = tasks
      @sprint = sprint
    end

    def call
      roots = @tasks.pluck(:id)
      return 0 if roots.empty?

      ids = roots.dup
      frontier = roots
      while frontier.any?
        frontier = Task.where(parent_id: frontier).pluck(:id) - ids
        ids.concat(frontier)
      end
      Task.where(id: ids).update_all(sprint_id: @sprint&.id, updated_at: Time.current)
      roots.size
    end
  end
end
