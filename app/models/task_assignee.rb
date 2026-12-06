class TaskAssignee < ApplicationRecord
  include Tenant::Scoped

  belongs_to :task
  belongs_to :user

  validates :user_id, uniqueness: { scope: :task_id }
  validate :user_is_project_member

  after_create_commit { Notifications::Dispatch.call(kind: "task_assigned", task: task, recipients: [ user ]) }

  private

  def user_is_project_member
    return unless task && user_id

    errors.add(:user, "must be a member of the project") unless task.project.project_memberships.exists?(user_id: user_id)
  end
end
