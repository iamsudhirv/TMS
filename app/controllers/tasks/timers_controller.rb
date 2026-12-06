module Tasks
  class TimersController < BaseController
    before_action :set_task

    def create
      # A timer counts toward the stage the ticket is in for that person: QA for the QA member, verification for the reporter.
      phase = @task.phase_for(current_user)
      entry = TimeEntry.new(task: @task, user: current_user, started_at: Time.current, source: "timer", phase: phase)
      authorize entry, :create?
      # One running timer per person across every organization they belong to.
      Tenant.unscoped { TimeEntry.where(user_id: current_user.id, ended_at: nil).find_each(&:stop!) }
      entry.save!
      redirect_back_or_to task_path(@task, anchor: "time"), notice: "Timer started on #{@task.key}."
    end

    def destroy
      entry = TimeEntry.running.find_by!(task_id: @task.id, user_id: current_user.id)
      authorize entry, :destroy?
      entry.stop!
      redirect_back_or_to task_path(@task, anchor: "time"), notice: "Logged #{entry.minutes} min on #{@task.key}."
    end
  end
end
