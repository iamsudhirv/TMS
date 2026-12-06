class NotificationEmailJob < ApplicationJob
  queue_as :mailers
  discard_on ActiveRecord::RecordNotFound

  def perform(notification_id, organization_id)
    organization = Organization.find(organization_id)
    Tenant.with(organization) do
      notification = Notification.find(notification_id)
      return if notification.emailed_at? || !notification.email_enabled?

      NotificationMailer.notification(notification.id).deliver_now
      notification.update_columns(emailed_at: Time.current)
    end
  end
end
