module Notifications
  # Creates in-app notifications (and queues emails) for the given users.
  # Never notifies the actor, inactive members, or people who can't see the task.
  class Dispatch
    def self.call(...) = new(...).call

    def initialize(kind:, task:, recipients:, actor: Current.user, data: {})
      @kind = kind
      @task = task
      @recipients = Array(recipients)
      @actor = actor
      @data = data
    end

    def call
      eligible.filter_map do |user|
        notification = Notification.create!(recipient: user, actor: @actor, task: @task, kind: @kind, data: payload)
        NotificationEmailJob.perform_later(notification.id, @task.organization_id) if notification.email_enabled?
        notification
      end
    end

    private

    def payload
      { "task_key" => @task.key, "task_title" => @task.title, "project" => @task.project.name, "actor_name" => @actor&.full_name }.merge(@data.stringify_keys)
    end

    def eligible
      users = @recipients.compact.uniq.reject { |u| u.id == @actor&.id }
      memberships = Membership.active.where(user_id: users.map(&:id)).includes(:role, :user).index_by(&:user_id)
      users.select do |user|
        membership = memberships[user.id]
        membership && TaskPolicy.new(PolicyContext.new(user, membership), @task).show?
      end
    end
  end
end
