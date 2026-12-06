class ActivityLogsController < ApplicationController
  def index
    authorize ActivityLog
    scope = policy_scope(ActivityLog).recent.includes(:user)
    scope = scope.where(trackable_type: params[:type]) if params[:type].in?(%w[Organization Membership Role Invitation Project Task])
    @pagy, activity_logs = pagy(:offset, scope, limit: 25)
    @activity_logs = ActivityLog.with_targets(activity_logs)
  end
end
