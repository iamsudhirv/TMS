class NotificationPolicy < ApplicationPolicy
  def index? = true
  def update? = record.recipient_id == context.user.id
  def mark_all_read? = true

  class Scope < Scope
    def resolve = scope.where(recipient_id: context.user.id)
  end
end
