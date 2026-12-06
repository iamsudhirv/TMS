class CommentPolicy < ApplicationPolicy
  def create? = TaskPolicy.new(context, record.task).comment?
  def update? = author? && create?
  def destroy? = (author? && TaskPolicy.new(context, record.task).show?) || context.org_admin? || can?("tasks.update")

  private

  def author? = record.user_id == context.user.id
end
