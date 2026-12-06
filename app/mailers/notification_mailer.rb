class NotificationMailer < ApplicationMailer
  def notification(notification_id)
    @notification = Notification.includes(:recipient, :task).find(notification_id)
    @task = @notification.task
    @url = task_url(@task)
    @text = NotificationsHelper.sentence(@notification)
    mail to: @notification.recipient.email, subject: "[#{@notification.data['project']}] #{@text}"
  end
end
