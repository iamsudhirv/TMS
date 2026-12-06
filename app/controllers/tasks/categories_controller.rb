module Tasks
  # "Add category" popup on the task page: creates an organization category and puts the task in it. Errors are
  # streamed back into the popup so the person stays on the task page.
  class CategoriesController < BaseController
    before_action :set_task

    def create
      authorize @task, :update?
      authorize :task_option, :create?
      category = TaskCategory.new(params.expect(category: %i[name color]))
      if category.save && @task.update(task_category: category)
        redirect_to task_path(@task), notice: "Category \"#{category.name}\" created and set on #{@task.key}."
      else
        errors = category.errors.any? ? category : @task
        respond_to do |format|
          format.turbo_stream { render turbo_stream: turbo_stream.update("category-modal-errors", partial: "shared/form_errors", locals: { record: errors }), status: :unprocessable_content }
          format.html { redirect_to task_path(@task), alert: errors.errors.full_messages.to_sentence }
        end
      end
    end
  end
end
