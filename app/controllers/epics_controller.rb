class EpicsController < ApplicationController
  before_action :set_project, only: %i[index new create]
  before_action :set_epic, only: %i[show edit update destroy]

  def index
    authorize @project, :show?
    @epics = policy_scope(Epic).where(project_id: @project.id).ordered.to_a
    @counts = Epic.progress_counts(@epics)
  end

  def show
    authorize @epic
    @project = @epic.project
    @progress = @epic.progress
    in_epic = policy_scope(Task).where(epic_id: @epic.id)
    @stories = in_epic.stories.includes(:project, :task_status, :subtasks).order(:number).to_a
    @story_progress = @stories.index_with(&:progress)
    @pagy, @tasks = pagy(:offset, in_epic.where.not(task_type: "story").top_level.includes(:project, :task_status, { assignees: :avatar_attachment }).order(:number), limit: 25)
    @by_status = @epic.tasks.work_items.joins(:task_status).group("task_statuses.name").count
    @report = Reports::Tasks.call(scope: in_epic.work_items)
  end

  def new
    @epic = Epic.new(project: @project)
    authorize @epic
  end

  def create
    @epic = Epic.new(epic_params.merge(project: @project, created_by: current_user))
    authorize @epic
    if @epic.save
      redirect_to epic_path(@epic), notice: "#{helpers.epic_label} created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @epic
    @project = @epic.project
  end

  def update
    authorize @epic
    @project = @epic.project
    if @epic.update(epic_params)
      redirect_to epic_path(@epic), notice: "#{helpers.epic_label} updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @epic
    project = @epic.project
    @epic.destroy
    redirect_to project_epics_path(project), notice: "#{helpers.epic_label} deleted. Its tasks were kept."
  end

  private

  def set_project = @project = policy_scope(Project).find(params[:project_id])

  def set_epic = @epic = policy_scope(Epic).includes(:project).find(params[:id])

  def epic_params = params.expect(epic: %i[name description color status start_date due_date])
end
