module Tasks
  class WatchesController < BaseController
    before_action :set_task

    def create
      authorize @task, :watch?
      @task.watch!(current_user)
      redirect_to task_path(@task), notice: "You're watching #{@task.key}."
    end

    def destroy
      authorize @task, :watch?
      @task.unwatch!(current_user)
      redirect_to task_path(@task), notice: "You stopped watching #{@task.key}."
    end
  end
end
