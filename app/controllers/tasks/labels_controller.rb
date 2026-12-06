module Tasks
  # "Add label" popup on the task page: creates an organization label and adds it to the task (its other labels stay).
  # Errors are streamed back into the popup so the person stays on the task page.
  class LabelsController < BaseController
    before_action :set_task

    def create
      authorize @task, :update?
      authorize :task_option, :create?
      label = Label.new(params.expect(label: %i[name color]))
      if label.save && @task.update(label_ids: @task.label_ids + [ label.id ])
        redirect_to task_path(@task), notice: "Label \"#{label.name}\" created and added to #{@task.key}."
      else
        errors = label.errors.any? ? label : @task
        respond_to do |format|
          format.turbo_stream { render turbo_stream: turbo_stream.update("label-modal-errors", partial: "shared/form_errors", locals: { record: errors }), status: :unprocessable_content }
          format.html { redirect_to task_path(@task), alert: errors.errors.full_messages.to_sentence }
        end
      end
    end
  end
end
