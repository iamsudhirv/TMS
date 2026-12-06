module Tasks
  class PullRequestsController < BaseController
    before_action :set_task, only: :create

    def create
      authorize @task, :manage_pull_requests?
      attrs = params.expect(pull_request: %i[url title])
      pull_request = @task.pull_requests.new(url: attrs[:url], title: attrs[:title], added_by: current_user)
      if pull_request.save
        Activities::Record.call(trackable: @task, action: "pull_request_added", current: { url: pull_request.url })
        redirect_to after_create_path, notice: "Pull request linked to #{@task.key}."
      else
        redirect_to after_create_path, alert: pull_request.errors.full_messages.to_sentence
      end
    end

    # Back to the board when the link was added from a board card; otherwise to the task.
    def after_create_path = params[:return_to] == "board" ? project_board_path(@task.project) : task_path(@task, anchor: "pull-requests")
    private :after_create_path

    def destroy
      pull_request = PullRequest.find(params[:id])
      set_task(pull_request.task_id)
      authorize @task, :manage_pull_requests?
      pull_request.destroy!
      Activities::Record.call(trackable: @task, action: "pull_request_removed", previous: { url: pull_request.url })
      redirect_to task_path(@task, anchor: "pull-requests"), notice: "Pull request removed."
    end
  end
end
