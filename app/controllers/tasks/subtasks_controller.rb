module Tasks
  class SubtasksController < BaseController
    before_action :set_task

    def create
      subtask = Task.new(project: @task.project, parent: @task, reporter: current_user,
                         title: params.expect(task: [ :title ])[:title], priority: @task.priority, task_type: "task")
      authorize subtask, :create?
      if subtask.save
        redirect_to task_path(@task, anchor: "subtasks"), notice: "Subtask #{subtask.key} added."
      else
        redirect_to task_path(@task, anchor: "subtasks"), alert: subtask.errors.full_messages.to_sentence
      end
    end
  end
end
