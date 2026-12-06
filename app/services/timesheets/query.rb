module Timesheets
  # Time entries for one week, limited to what the person may see (shared by the page and exports).
  class Query
    Result = Struct.new(:scope, :week_start, :can_view_all, keyword_init: true)

    def self.call(context:, params:) = new(context, params).call

    def initialize(context, params)
      @context = context
      @params = params.respond_to?(:with_indifferent_access) ? params.with_indifferent_access : params
    end

    def call
      week_start = (Date.iso8601(@params[:week].to_s) rescue Date.current).beginning_of_week
      scope = TimeEntryPolicy::Scope.new(@context, TimeEntry).resolve.finished.between(week_start.in_time_zone, (week_start + 7).in_time_zone).includes(:task, :project, :user)
      can_view_all = TimeEntryPolicy.new(@context, TimeEntry.new).view_all?
      scope = scope.where(user_id: @params[:user_id].presence || @context.user.id) unless @params[:user_id] == "all" && can_view_all
      scope = scope.where(project_id: @params[:project_id]) if @params[:project_id].present?
      Result.new(scope: scope, week_start: week_start, can_view_all: can_view_all)
    end
  end
end
