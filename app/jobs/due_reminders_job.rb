# Run daily (see `bin/rails tasku:due_reminders`). Safe to run more often: each task/person is reminded at most once per kind per day.
class DueRemindersJob < ApplicationJob
  queue_as :low

  def perform
    Organization.active.find_each do |organization|
      next unless organization.due_reminders? # switched off in the organization's settings

      Tenant.with(organization) do
        remind(Task.open.where(due_date: Date.current..Date.current + 1), "due_soon")
        remind(Task.open.where("tasks.due_date < ?", Date.current), "overdue")
      end
    end
  end

  private

  def remind(scope, kind)
    scope.includes(:assignees, :project, :task_status).find_each do |task|
      recipients = task.assignees.reject do |user|
        Notification.where(task_id: task.id, recipient_id: user.id, kind: kind).where("created_at > ?", 20.hours.ago).exists?
      end
      Notifications::Dispatch.call(kind: kind, task: task, recipients: recipients, actor: nil, data: { due_date: task.due_date.iso8601 })
    end
  end
end
