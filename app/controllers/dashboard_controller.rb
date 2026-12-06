class DashboardController < ApplicationController
  def show
    skip_authorization
    @overview = Dashboard::Overview.call(tasks: policy_scope(Task), projects: policy_scope(Project), entries: policy_scope(TimeEntry), user: current_user)
    @can_report = policy(:report).show?
    @pending_invitations_count = Invitation.pending.count if policy(Invitation).index?
    @recent_activity = ActivityLog.with_targets(policy_scope(ActivityLog).recent.limit(8)) if policy(ActivityLog).index?
  end
end
