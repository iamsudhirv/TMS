class GanttsController < ApplicationController
  def show
    @project = policy_scope(Project).find(params[:project_id])
    authorize @project, :show?
    scope = policy_scope(Task).where(project_id: @project.id).includes(:task_status, :subtasks, :project, :epic)
    @epics = policy_scope(Epic).where(project_id: @project.id).ordered
    @by_epic = params[:by] == "epic"
    scope = scope.where(epic_id: (params[:epic] == "none" ? nil : params[:epic])) if params[:epic].present?
    scope = scope.left_joins(:epic).order(Arel.sql("epics.name ASC NULLS LAST")) if @by_epic
    scope = scope.order(Arel.sql("COALESCE(tasks.start_date, tasks.due_date) ASC NULLS LAST, tasks.number ASC"))
    @pagy, page_tasks = pagy(:offset, scope, limit: 40)
    tasks = page_tasks.to_a
    @scale = params[:scale].in?(Gantt::Layout::SCALES.keys) ? params[:scale] : "week"
    @gantt = Gantt::Layout.call(tasks: tasks, scale: @scale)
  end
end
