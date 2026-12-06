class TimesheetsController < ApplicationController
  def show
    authorize TimeEntry, :index?
    result = Timesheets::Query.call(context: policy_context, params: params)
    scope = result.scope
    @week_start = result.week_start
    @can_view_all = result.can_view_all
    @people = User.where(id: Membership.active.select(:user_id)).order(:first_name, :last_name) if @can_view_all
    @projects = policy_scope(Project).order(:name)

    @total_minutes = scope.sum(:minutes)
    week_rows = scope.except(:includes, :order).pluck(:started_at, :minutes)
    @entry_count = week_rows.size
    @day_minutes = week_rows.each_with_object(Hash.new(0)) { |(at, mins), totals| totals[at.in_time_zone.to_date] += mins }
    @week_days = (@week_start..(@week_start + 6)).to_a
    @filtered = params[:project_id].present? || (@can_view_all && params[:user_id].present?)
    scope = scope.includes(user: :avatar_attachment) if @can_view_all
    @pagy, entries = pagy(:offset, scope.recent, limit: 50)
    @entries = entries.to_a
    @by_day = @entries.group_by { |e| e.started_at.in_time_zone.to_date }
  end
end
