module Tasks
  # "Add epic" popup on the task page: creates an epic in the task's project and puts the task in it. Errors are
  # streamed back into the popup so the person stays on the task page.
  class EpicsController < BaseController
    before_action :set_task

    def create
      authorize @task, :update?
      epic = Epic.new(epic_params.merge(project: @task.project, created_by: current_user))
      authorize epic, :create?
      saved = false
      Epic.transaction do
        if epic.save
          if @task.update(epic: epic)
            saved = true
          else
            epic.errors.merge!(@task.errors)
            raise ActiveRecord::Rollback
          end
        end
      end
      if saved
        redirect_to task_path(@task), notice: "#{helpers.epic_label} \"#{epic.name}\" created and added to #{@task.key}."
      else
        respond_with_errors(epic, "epic-modal-errors")
      end
    end

    private

    def epic_params = params.expect(epic: %i[name description color start_date due_date])

    def respond_with_errors(record, target)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.update(target, partial: "shared/form_errors", locals: { record: record }), status: :unprocessable_content }
        format.html { redirect_to task_path(@task), alert: record.errors.full_messages.to_sentence }
      end
    end
  end
end
