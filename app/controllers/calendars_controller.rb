class CalendarsController < ApplicationController
  def show
    @project = policy_scope(Project).find(params[:project_id]) if params[:project_id]
    @project ? authorize(@project, :show?) : authorize(Task, :index?)
    @statuses = TaskStatus.ordered
    @month = (Date.strptime(params[:month].to_s, "%Y-%m") rescue Date.current).beginning_of_month
    @grid_start = @month.beginning_of_week
    @grid_end = @month.end_of_month.end_of_week

    scope = policy_scope(Task).where(due_date: @grid_start..@grid_end).includes(:task_status, :project)
    scope = scope.where(project_id: @project.id) if @project
    scope = scope.where(id: TaskAssignee.where(user_id: current_user.id).select(:task_id)) if params[:assignee] == "me"
    @tasks_by_day = scope.ordered.group_by(&:due_date)

    projects = policy_scope(Project).open.where(due_date: @grid_start..@grid_end)
    @projects_by_day = @project ? {} : projects.order(:name).group_by(&:due_date)
  end
end
