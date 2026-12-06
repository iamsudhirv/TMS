class SprintsController < ApplicationController
  before_action :set_project, only: %i[index new create]
  before_action :set_sprint, only: %i[show edit update destroy start complete add_tasks remove_task]

  def index
    authorize @project, :show?
    @sprints = policy_scope(Sprint).where(project_id: @project.id).recent_first.to_a
    @progress = @sprints.index_with(&:progress)
  end

  def show
    authorize @sprint
    @project = @sprint.project
    @progress = @sprint.progress
    @burndown = Sprints::Burndown.call(sprint: @sprint)
    @pagy, @tasks = pagy(:offset, policy_scope(Task).where(sprint_id: @sprint.id).includes(:project, :task_status, :epic, { assignees: :avatar_attachment }).order(:number), limit: 30)
    @effort = sprint_effort
    @backlog = policy_scope(Task).where(project_id: @project.id, sprint_id: nil, parent_id: nil).open.includes(:project).order(:number).limit(100).to_a if policy(@sprint).manage_tasks?
    @other_sprints = policy_scope(Sprint).where(project_id: @project.id, state: "planned").where.not(id: @sprint.id).order(:start_date) if @sprint.active?
  end

  def new
    @sprint = Sprint.new(project: @project, start_date: Date.current, end_date: Date.current + 13, name: next_name)
    authorize @sprint
  end

  def create
    @sprint = Sprint.new(sprint_params.merge(project: @project, created_by: current_user))
    authorize @sprint
    if @sprint.save
      redirect_to sprint_path(@sprint), notice: "#{@sprint.name} created. Add tasks from the backlog, then start it."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @sprint
    @project = @sprint.project
  end

  def update
    authorize @sprint
    @project = @sprint.project
    if @sprint.update(sprint_params)
      redirect_to sprint_path(@sprint), notice: "Sprint updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @sprint
    project = @sprint.project
    @sprint.destroy
    redirect_to project_sprints_path(project), notice: "#{@sprint.name} deleted. Its tasks went back to the backlog."
  end

  def start
    authorize @sprint
    if @sprint.update(state: "active", started_at: Time.current)
      redirect_to sprint_path(@sprint), notice: "#{@sprint.name} started."
    else
      redirect_to sprint_path(@sprint), alert: @sprint.errors.full_messages.to_sentence
    end
  end

  def complete
    authorize @sprint
    result = Sprints::Complete.call(sprint: @sprint, move_to: params[:move_to])
    if result.success?
      redirect_to sprint_path(@sprint), notice: "#{@sprint.name} completed.#{" #{result.moved} unfinished task#{'s' if result.moved != 1} moved on." if result.moved.positive?}"
    else
      redirect_to sprint_path(@sprint), alert: result.error
    end
  end

  def add_tasks
    authorize @sprint, :manage_tasks?
    ids = Array(params[:task_ids]).compact_blank.map(&:to_i)
    count = Sprints::Assign.call(tasks: policy_scope(Task).where(project_id: @sprint.project_id, id: ids, parent_id: nil), sprint: @sprint)
    redirect_to sprint_path(@sprint), notice: "#{count} task#{'s' if count != 1} added to #{@sprint.name}."
  end

  def remove_task
    authorize @sprint, :manage_tasks?
    task = policy_scope(Task).where(sprint_id: @sprint.id, parent_id: nil).includes(:project).find(params[:task_id])
    Sprints::Assign.call(tasks: Task.where(id: task.id), sprint: nil)
    redirect_to sprint_path(@sprint), notice: "#{task.key} moved back to the backlog."
  end

  private

  def set_project = @project = policy_scope(Project).find(params[:project_id])

  def set_sprint = @sprint = policy_scope(Sprint).includes(:project).find(params[:id])

  def sprint_params = params.expect(sprint: %i[name goal start_date end_date])

  def next_name = "Sprint #{Sprint.where(project_id: @project.id).count + 1}"

  # Estimate vs actual (Dev + QA) over every ticket in the sprint; non-admins only see their own logged time, like the other reports.
  def sprint_effort
    Reports::Effort.call(entries: policy_scope(TimeEntry).where(project_id: @sprint.project_id), tasks: policy_scope(Task).where(sprint_id: @sprint.id),
                         from: @sprint.start_date, to: @sprint.end_date, ticket_ids: Task.where(sprint_id: @sprint.id).pluck(:id))
  end
end
