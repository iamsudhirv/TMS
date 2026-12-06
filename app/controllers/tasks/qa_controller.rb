module Tasks
  # "Assign to QA", approve and send back — all on the same ticket (no separate QA ticket).
  class QaController < BaseController
    before_action :set_task

    def assign
      authorize @task, :assign_qa?
      candidates = @task.project.project_memberships.pluck(:user_id)
      qa_id = params[:qa_assignee_id].to_i
      return back(alert: "Pick a member of this project.") unless candidates.include?(qa_id)

      result = Qa::HandOver.assign(task: @task, user: current_user, qa_assignee_id: qa_id, qa_hours: params[:qa_hours_required])
      back(result.success? ? { notice: "#{@task.key} is ready for QA — assigned to #{@task.qa_assignee.full_name}." } : { alert: result.error })
    end

    def approve
      authorize @task, :qa_review?
      result = Qa::HandOver.approve(task: @task, user: current_user, note: params[:note])
      back(result.success? ? { notice: "#{@task.key} approved by QA — handed to #{@task.reporter.full_name} to verify." } : { alert: result.error })
    end

    def send_back
      authorize @task, :qa_review?
      result = Qa::HandOver.send_back(task: @task, user: current_user, note: params[:note])
      back(result.success? ? { notice: "#{@task.key} sent back to development." } : { alert: result.error })
    end

    # Dev and QA each enter how many hours their part will take, so the reports compare like with like.
    def estimate
      qa = params[:phase] == "qa"
      authorize @task, (qa ? :estimate_qa? : :estimate_dev?)
      attribute = qa ? :qa_hours_required : :hours_required
      previous = @task[attribute]
      if @task.update(attribute => params[:hours])
        Activities::Record.call(trackable: @task, action: "estimate_set", previous: { hours: previous&.to_f, phase: qa ? "QA" : "Dev" }.compact, current: { hours: @task[attribute]&.to_f, phase: qa ? "QA" : "Dev" }.compact, user: current_user)
        back(notice: "#{qa ? 'QA' : 'Dev'} estimate saved: #{@task[attribute]&.to_f}h.")
      else
        back(alert: @task.errors.full_messages.to_sentence)
      end
    end

    def verify
      authorize @task, :verify?
      result = Qa::HandOver.verify(task: @task, user: current_user, note: params[:note])
      back(result.success? ? { notice: "#{@task.key} verified and closed." } : { alert: result.error })
    end

    def reopen
      authorize @task, :verify?
      result = Qa::HandOver.reopen(task: @task, user: current_user, note: params[:note])
      back(result.success? ? { notice: "#{@task.key} reopened and sent back to development." } : { alert: result.error })
    end

    private

    def back(flash_options) = redirect_back_or_to(task_path(@task, anchor: "effort"), **flash_options)
  end
end
