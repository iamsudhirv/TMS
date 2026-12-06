module Sprints
  # Closes the active sprint. Work that isn't done goes back to the backlog or into another open sprint of the same project;
  # finished work stays with the sprint so its numbers never change afterwards.
  class Complete
    Result = Struct.new(:success?, :error, :moved, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(sprint:, move_to: nil)
      @sprint = sprint
      @move_to = move_to.to_s
    end

    def call
      return Result.new(success?: false, error: "Only an active sprint can be completed.") unless @sprint.active?

      target = target_sprint
      return Result.new(success?: false, error: "Choose the backlog or a planned sprint of this project.") if @move_to.present? && @move_to != "backlog" && target.nil?

      moved = 0
      Sprint.transaction do
        # Subtasks follow their parent, so only top-level work is named; Assign takes its subtasks along.
        moved = Sprints::Assign.call(tasks: @sprint.tasks.top_level.open, sprint: target)
        @sprint.update!(state: "completed", completed_at: Time.current)
      end
      Result.new(success?: true, moved: moved)
    rescue ActiveRecord::RecordInvalid => e
      Result.new(success?: false, error: e.record.errors.full_messages.to_sentence)
    end

    private

    def target_sprint
      return nil if @move_to.blank? || @move_to == "backlog"

      Sprint.where(project_id: @sprint.project_id, state: "planned").find_by(id: @move_to)
    end
  end
end
