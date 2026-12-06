module Tasks
  # "Add sprint" popup on the task page: creates a sprint in the task's project and moves the task (with its subtasks)
  # into it. Errors are streamed back into the popup so the person stays on the task page.
  class SprintsController < BaseController
    before_action :set_task

    def create
      authorize @task, :update?
      sprint = Sprint.new(sprint_params.merge(project: @task.project, created_by: current_user))
      authorize sprint, :create?
      if sprint.save
        Sprints::Assign.call(tasks: Task.where(id: @task.id), sprint: sprint)
        redirect_to task_path(@task), notice: "#{sprint.name} created and #{@task.key} added to it."
      else
        respond_to do |format|
          format.turbo_stream { render turbo_stream: turbo_stream.update("sprint-modal-errors", partial: "shared/form_errors", locals: { record: sprint }), status: :unprocessable_content }
          format.html { redirect_to task_path(@task), alert: sprint.errors.full_messages.to_sentence }
        end
      end
    end

    private

    def sprint_params = params.expect(sprint: %i[name goal start_date end_date])
  end
end
