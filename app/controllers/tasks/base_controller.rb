module Tasks
  # Shared lookup for controllers nested under a task: the task is always loaded through the policy scope.
  class BaseController < ApplicationController
    private

    def set_task(id = params[:task_id]) = @task = policy_scope(Task).includes(:project).find(id)
  end
end
