class TaskPolicy < ApplicationPolicy
  def index? = can?("tasks.view")
  def show? = can?("tasks.view") && project_visible?
  def create? = can?("tasks.create") && project_writable?
  def update? = project_writable? && (can?("tasks.update") || (can?("tasks.update_own") && involved?))
  def destroy? = can?("tasks.delete") && project_writable?
  def assign? = can?("tasks.assign") && update?
  def duplicate? = create?
  def comment? = can?("comments.create") && show? && project_writable?
  def attach? = can?("attachments.create") && show? && project_writable?
  def remove_attachment? = update?
  def manage_dependencies? = update?
  def watch? = show?
  def manage_pull_requests? = update?
  def log_time? = can?("time.track") && show? && project_writable?
  def move? = update?
  # Hand a ticket to QA: whoever may edit it (the developer, a lead, an admin).
  def assign_qa? = update?
  # Approve or send back: the QA member on the ticket, or anyone allowed to review work.
  def qa_review? = project_writable? && record.qa_assignee_id.present? && (record.qa_assignee_id == context.user.id || can?("tasks.review"))
  # Verify and close, or reopen: the reporter, or anyone who can edit the ticket.
  def verify? = project_writable? && record.awaiting_verification? && (record.reporter_id == context.user.id || can?("tasks.update"))
  def log_verify_time? = log_time? && record.awaiting_verification? && (record.reporter_id == context.user.id || can?("tasks.update"))
  # Each person sizes their own part: the assigned developers (or editors) the Dev hours, the QA member the QA hours.
  def estimate_dev? = update? || (project_writable? && record.task_assignees.exists?(user_id: context.user.id))
  def estimate_qa? = record.qa_assignee_id.present? && project_writable? && (record.qa_assignee_id == context.user.id || update?)
  def log_qa_time? = log_time? && record.qa_assignee_id.present? && (record.qa_assignee_id == context.user.id || can?("tasks.update"))

  # What the board may offer to drag for this user: every card, only their own, or none.
  def movable_scope
    return :none unless project_writable?

    can?("tasks.update") ? :all : (can?("tasks.update_own") ? :own : :none)
  end

  def movable?(task, assignee_ids)
    scope = movable_scope
    scope == :all || (scope == :own && (task.reporter_id == context.user.id || assignee_ids.include?(context.user.id)))
  end

  private

  def project = record.project

  def project_visible? = project && ProjectPolicy.new(context, project).show?

  # Archived projects and project-level viewers are read-only.
  def project_writable?
    project_visible? && !project.archived? && project.role_of(context.user) != "viewer"
  end

  def involved?
    record.reporter_id == context.user.id || record.task_assignees.exists?(user_id: context.user.id)
  end

  class Scope < Scope
    def resolve
      return scope.none unless context.can?("tasks.view")

      scope.where(project_id: ProjectPolicy::Scope.new(context, Project).resolve.select(:id))
    end
  end
end
