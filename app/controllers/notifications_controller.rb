class NotificationsController < ApplicationController
  def index
    authorize Notification
    scope = policy_scope(Notification).recent.includes(:actor, :task)
    scope = scope.unread if params[:filter] == "unread"
    @pagy, @notifications = pagy(:offset, scope, limit: 25)
  end

  # Marks one notification read and goes to the task it is about.
  def update
    notification = policy_scope(Notification).find(params[:id])
    authorize notification
    notification.read!
    target = if notification.data["export_id"]
               exports_path
    elsif notification.task && policy_scope(Task).exists?(notification.task_id)
               task_path(notification.task)
    else
               notifications_path
    end
    redirect_to target
  end

  def mark_all_read
    authorize Notification
    policy_scope(Notification).unread.update_all(read_at: Time.current)
    redirect_to notifications_path, notice: "All notifications marked as read."
  end
end
