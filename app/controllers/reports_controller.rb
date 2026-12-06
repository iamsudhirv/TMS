class ReportsController < ApplicationController
  def show
    authorize :report, :show?
    @project = policy_scope(Project).find(params[:project_id]) if params[:project_id]
    authorize @project, :show? if @project

    scope = policy_scope(Task)
    scope = scope.where(project_id: @project.id) if @project
    @report = Reports::Tasks.call(scope: scope)

    entries = policy_scope(TimeEntry)
    entries = entries.where(project_id: @project.id) if @project
    @time = Reports::Hours.call(scope: entries)
    @time_scope_note = policy(TimeEntry).view_all? ? "Everyone's time" : "Your time only"
  end
end
