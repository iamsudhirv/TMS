class ProjectsController < ApplicationController
  include StagesUploads

  before_action :set_project, only: %i[show edit update destroy archive unarchive activity]
  before_action :load_form_options, only: %i[new create edit update]

  def index
    authorize Project
    scope = policy_scope(Project).includes({ project_manager: :avatar_attachment }, :project_category, :project_tags).with_attached_logo
    scope = scope.where("projects.name ILIKE :q OR projects.code ILIKE :q", q: "%#{Project.sanitize_sql_like(params[:q])}%") if params[:q].present?
    scope = scope.where(status: params[:status]) if params[:status].in?(Project::STATUSES)
    scope = scope.where.not(status: "archived") unless params[:status] == "archived"
    scope = scope.where(priority: params[:priority]) if params[:priority].in?(Project::PRIORITIES)
    @stats = Projects::Stats.for_projects(policy_scope(Project))
    @view = params[:view] == "table" ? "table" : "cards"
    @pagy, @projects = pagy(:offset, scope.order(:name), limit: (@view == "cards" ? 12 : 20))
    load_ticket_counts
    @member_counts = ProjectMembership.where(project_id: @projects.map(&:id)).group(:project_id).count
  end

  def show
    authorize @project
    @memberships = @project.project_memberships.includes(user: :avatar_attachment).order(:created_at)
    tasks = Task.where(project_id: @project.id)
    @task_counts = { total: tasks.count, open: tasks.open.count, done: tasks.done.count, overdue: tasks.overdue.count }
    @report = Reports::Tasks.call(scope: tasks)
    week = 7.days.ago
    @summary = { completed: tasks.done.where(completed_at: week..).count, updated: tasks.where(updated_at: week..).count, created: tasks.where(created_at: week..).count,
                 due_soon: tasks.open.where(due_date: Date.current..(Date.current + 7)).count }
    @overdue = tasks.overdue.includes(:project, :task_status).order(:due_date, :number).limit(5).to_a
    @due_soon = tasks.open.where(due_date: Date.current..(Date.current + 7)).includes(:project, :task_status).order(:due_date, :number).limit(5).to_a
    @logged_minutes = policy_scope(TimeEntry).where(project_id: @project.id).finished.sum(:minutes)
    @recent_activity = ActivityLog.with_targets(
      ActivityLog.where(trackable_type: "Project", trackable_id: @project.id).or(ActivityLog.where(trackable_type: "Task", trackable_id: tasks.select(:id))).recent.limit(8)
    )
  end

  def new
    @project = Project.new(project_manager_id: current_user.id, visibility: current_organization.default_visibility)
    authorize @project
  end

  def create
    @project = Project.new(project_params)
    authorize @project
    if @project.save
      stage_project_logo
      redirect_to @project, notice: "Project #{@project.code} created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @project, :update?
  end

  def update
    authorize @project
    @project.logo.purge if params[:remove_logo] == "1"
    if @project.update(project_params)
      stage_project_logo
      redirect_to edit_project_path(@project), notice: "Project settings saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def archive
    authorize @project
    @project.archive!
    redirect_to projects_path, notice: "#{@project.name} was archived."
  end

  def unarchive
    authorize @project, :archive?
    @project.unarchive!
    redirect_to @project, notice: "#{@project.name} was restored."
  end

  def destroy
    authorize @project
    @project.destroy!
    redirect_to projects_path, notice: "Project deleted."
  end

  def activity
    authorize @project, :show?
    scope = ActivityLog.where(trackable_type: "Project", trackable_id: @project.id).recent.includes(user: :avatar_attachment)
    @pagy, activity_logs = pagy(:offset, scope, limit: 25)
    @activity_logs = ActivityLog.with_targets(activity_logs)
  end

  private

  # Tickets per project and status for the list (one grouped query): total, done and left, plus the per-status split.
  def load_ticket_counts
    TaskStatus.ensure_defaults!
    @task_statuses = TaskStatus.ordered.to_a
    done_ids = @task_statuses.select(&:done?).map(&:id)
    counts = Task.where(project_id: @projects.map(&:id)).group(:project_id, :task_status_id).count
    @tickets = @projects.to_h do |project|
      by_status = @task_statuses.to_h { |s| [ s.id, counts.fetch([ project.id, s.id ], 0) ] }
      total = by_status.values.sum
      done = by_status.slice(*done_ids).values.sum
      [ project.id, { by_status: by_status, total: total, done: done, left: total - done } ]
    end
  end

  # Loaded through the policy scope: other organizations' and private projects are simply "not found".
  def set_project = @project = policy_scope(Project).find(params[:id])

  def load_form_options
    @manager_options = User.where(id: Membership.active.select(:user_id)).order(:first_name, :last_name)
  end

  def stage_project_logo
    logo = params.dig(:project, :logo)
    return if logo.blank?

    result = stage_upload(@project, "logo", logo)
    flash[:alert] = result.errors.to_sentence if result.errors.any?
  end

  def project_params
    permitted = params.expect(project: %i[name code description project_manager_id start_date due_date priority status visibility
                                          budget estimated_hours department category_name tag_list completion_percentage])
    permitted.delete(:status) if permitted[:status] == "archived"
    permitted
  end
end
