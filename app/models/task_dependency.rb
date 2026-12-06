# `task` cannot be completed until `depends_on` is done.
class TaskDependency < ApplicationRecord
  include Tenant::Scoped

  belongs_to :task
  belongs_to :depends_on, class_name: "Task"

  validates :depends_on_id, uniqueness: { scope: :task_id }
  validate :different_tasks
  validate :same_project
  validate :no_cycle

  private

  def different_tasks
    errors.add(:depends_on, "can't be the task itself") if task_id.present? && task_id == depends_on_id
  end

  def same_project
    errors.add(:depends_on, "must be in the same project") if task && depends_on && task.project_id != depends_on.project_id
  end

  # Walks the blockers of `depends_on`; reaching `task` would close a loop.
  def no_cycle
    return unless task_id && depends_on_id && task_id != depends_on_id

    seen = Set.new
    queue = [ depends_on_id ]
    while (current = queue.shift)
      next unless seen.add?(current)

      if current == task_id
        errors.add(:depends_on, "would create a circular dependency")
        return
      end
      queue.concat(TaskDependency.where(task_id: current).pluck(:depends_on_id))
    end
  end
end
