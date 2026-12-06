class TasksController < ApplicationController
  SORTS = {
    "number" => "tasks.number DESC",
    "due" => "tasks.due_date ASC NULLS LAST, tasks.number DESC",
    "priority" => "CASE tasks.priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END, tasks.number DESC",
    "title" => "LOWER(tasks.title) ASC",
    "status" => "task_statuses.position ASC, tasks.number DESC",
    "updated" => "tasks.updated_at DESC"
  }.freeze

  before_action :ensure_default_statuses
  before_action :set_project, only: %i[index new create]
  before_action :set_task, only: %i[show edit update destroy duplicate move]
  before_action :load_form_options, only: %i[new create edit update]

  def index
    authorize @project, :show?
    scope = filtered(policy_scope(Task).where(project_id: @project.id))
    load_filter_options
    @pagy, @tasks = pagy(:offset, listing(scope), limit: 25)
  end

  def mine
    authorize Task, :index?
    visible = policy_scope(Task)
    # Assigned to me = on my plate now: developing it, testing it (QA stage) or verifying it as its reporter.
    assigned = visible.where(id: TaskAssignee.where(user_id: current_user.id).select(:task_id))
                      .or(visible.where(qa_assignee_id: current_user.id, qa_result: nil))
                      .or(visible.where(reporter_id: current_user.id).where.not(verification_requested_at: nil))
    created = visible.where(reporter_id: current_user.id)
    @tab = params[:tab] == "created" ? "created" : "assigned"
    @counts = { "assigned" => assigned.open.count, "created" => created.open.count }
    scope = @tab == "created" ? created : assigned
    scope = scope.open unless params[:scope] == "all"
    @pagy, @tasks = pagy(:offset, listing(filtered(scope)), limit: 25)
    @assignable_users = User.where(id: Membership.active.select(:user_id)).order(:first_name, :last_name).to_a
    @can_add_to_project = @tasks.map(&:project).uniq.any? { |project| policy(project).manage_members? }
  end

  # "Assign" for the ticked rows of My tasks: adds one person as an assignee to every selected task they may be assigned to.
  def bulk_assign
    authorize Task, :index?
    user = User.where(id: Membership.active.select(:user_id)).find_by(id: params[:user_id])
    ids = Array(params[:task_ids]).compact_blank.map(&:to_i).first(200)
    return redirect_back_or_to(my_tasks_path, alert: "Choose a person to assign to.") unless user
    return redirect_back_or_to(my_tasks_path, alert: "Select at least one task.") if ids.empty?

    result = Hash.new(0)
    policy_scope(Task).where(id: ids).includes(:project).find_each { |task| result[assign_in_bulk(task, user)] += 1 }
    redirect_back_or_to my_tasks_path, **bulk_assign_flash(result, user)
  end

  def show
    authorize @task
    @subtasks_pagy, @subtasks = pagy(:offset, @task.subtasks.ordered.includes(:task_status, :project, assignees: :avatar_attachment), limit: 15, page_key: "subtasks_page")
    @comments_pagy, @comments = pagy(:offset, @task.comments.top_level.chronological.includes({ user: :avatar_attachment }, { replies: { user: :avatar_attachment } }), limit: 15, page_key: "comments_page")
    @blockers = @task.task_dependencies.includes(depends_on: %i[task_status project])
    @blocking = @task.dependent_links.includes(task: %i[task_status project])
    @pull_requests = @task.pull_requests.oldest_first.includes(:added_by)
    @logged_minutes = @task.logged_minutes
    @time_entries = policy_scope(TimeEntry).where(task_id: @task.id).recent.includes({ user: :avatar_attachment }, :task).limit(20)
    @my_timer = TimeEntry.running.exists?(task_id: @task.id, user_id: current_user.id)
    @effort = Tasks::Effort.call(task: @task)
    @phase_log = Tasks::PhaseLog.call(task: @task, entries: policy_scope(TimeEntry))
    @effort_people_visible = policy(TimeEntry).view_all?
    @qa_candidates = User.where(id: @task.project.project_memberships.select(:user_id)).order(:first_name, :last_name).to_a if policy(@task).assign_qa?
    @activity = ActivityLog.with_targets(ActivityLog.where(trackable_type: "Task", trackable_id: @task.id).recent.limit(30))
    @assignees = @task.assignees.includes(:avatar_attachment).to_a
    @reporter = User.with_attached_avatar.find(@task.reporter_id)
    @watchers = @task.watchers.includes(:avatar_attachment).limit(8).to_a
    @watcher_count = @task.task_watchers.count
    @attachments = @task.files_attachments.includes(:blob).to_a
    @statuses = TaskStatus.ordered
    @categories = TaskCategory.ordered
    @epics = policy_scope(Epic).where(project_id: @task.project_id).open.or(policy_scope(Epic).where(id: @task.epic_id)).ordered
    @sprints = open_sprints(@task.project_id, @task.sprint_id)
    @all_labels = Label.ordered
    @label_ids = @task.label_ids
    @member_users = User.where(id: @task.project.project_memberships.select(:user_id)).includes(:avatar_attachment).order(:first_name, :last_name).to_a
    @task_labels = @task.labels.to_a
  end

  def new
    @task = @project.tasks.new(task_status: TaskStatus.default, priority: current_organization.default_priority)
    @task.parent_key = policy_scope(Task).where(project_id: @project.id).find_by(id: params[:parent_id])&.key if params[:parent_id].present?
    @task.task_type = params[:type] if params[:type].in?(Task::TYPES)
    @task.sprint = policy_scope(Sprint).where(project_id: @project.id).open.find_by(id: params[:sprint_id]) if params[:sprint_id].present?
    @task.epic = policy_scope(Epic).where(project_id: @project.id).open.find_by(id: params[:epic_id]) if params[:epic_id].present?
    authorize @task
  end

  def create
    @task = @project.tasks.new(task_params.reverse_merge(reporter_id: current_user.id))
    authorize @task
    if @task.save(context: %i[create task_form]) # task_form: rules the organization may require of the form (due date, hours)
      redirect_to @task, notice: "#{@task.key} created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @task, :update?
  end

  def update
    authorize @task
    before = @task.assignee_ids.sort
    if @task.update(task_params)
      record_assignment_change(before)
      respond_to do |format|
        format.html { redirect_to @task, notice: "#{@task.key} updated." }
        format.json { render json: inline_edit_result }
      end
    else
      respond_to do |format|
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: { ok: false, error: @task.errors.full_messages.to_sentence }, status: :unprocessable_entity }
      end
    end
  end

  def destroy
    authorize @task
    project, parent = @task.project, @task.parent
    @task.destroy!
    redirect_to(parent || project_tasks_path(project), notice: "Task deleted.")
  end

  def duplicate
    authorize @task
    copy = Tasks::Duplicate.call(task: @task, user: current_user)
    redirect_to copy, notice: "Duplicated as #{copy.key}."
  end

  # Status change and/or reorder inside a column. JSON for the board's drag-and-drop, HTML for the "Move to" select.
  def move
    authorize @task
    status = TaskStatus.find(params.require(:status_id))
    result = Tasks::Move.call(task: @task, status: status, position: params[:position], user: current_user)
    # A ticket parked in "Ready for QA" with nobody to test it: the board asks who should.
    needs_qa = result.success? && status.ready_for_qa? && @task.qa_assignee_id.nil? && policy(@task).assign_qa?
    respond_to do |format|
      format.json { render json: { ok: result.success?, error: result.error, status: status.name, done: status.done?, needs_qa: needs_qa, qa_url: (assign_task_qa_path(@task) if needs_qa) }, status: (result.success? ? :ok : :unprocessable_entity) }
      format.html do
        flash[:assign_qa_task_id] = @task.id if needs_qa
        flash_opts = result.success? ? { notice: "#{@task.key} moved to #{status.name}." } : { alert: result.error }
        redirect_back_or_to task_path(@task), **flash_opts
      end
    end
  end

  private

  # The answer to an in-place edit from a table: the new cell markup for the field that was edited.
  INLINE_FIELDS = %w[hours_required start_date due_date priority].freeze

  def inline_edit_result
    field = params[:field].to_s
    return { ok: true } unless INLINE_FIELDS.include?(field)

    @task.reload
    value = field == "hours_required" ? @task.hours_required&.to_f : @task.public_send(field)
    { ok: true, field: field, value: value.to_s, html: helpers.task_cell_display(@task, field), overdue: @task.overdue? }
  end

  def ensure_default_statuses = TaskStatus.ensure_defaults!

  def set_project = @project = policy_scope(Project).find(params[:project_id])

  # Loaded through the policy scope so other organizations' and hidden projects' tasks are "not found".
  def set_task = @task = policy_scope(Task).includes(:project).find(params[:id])

  def load_form_options
    @project ||= @task.project
    @statuses = TaskStatus.ordered
    @categories = TaskCategory.ordered
    @epics = policy_scope(Epic).where(project_id: @project.id).open.or(policy_scope(Epic).where(id: @task&.epic_id)).ordered
    @sprints = open_sprints(@project.id, @task&.sprint_id)
    @all_labels = Label.ordered
    @member_users = User.where(id: @project.project_memberships.select(:user_id)).order(:first_name, :last_name)
    @reporter_options = (@member_users.to_a + [ current_user, @task&.reporter ].compact).uniq.sort_by { |u| u.full_name.downcase }
  end

  # Planned and active sprints of the project, plus the one the task is already in (even if it has since been completed).
  def open_sprints(project_id, current_id)
    scope = policy_scope(Sprint).where(project_id: project_id)
    scope.open.or(scope.where(id: current_id)).recent_first
  end

  def load_filter_options
    @statuses = TaskStatus.ordered
    @all_labels = Label.ordered
    @categories = TaskCategory.ordered
    @epics = policy_scope(Epic).where(project_id: @project.id).ordered
    @sprints = policy_scope(Sprint).where(project_id: @project.id).recent_first
    @member_users = User.where(id: @project.project_memberships.select(:user_id)).order(:first_name, :last_name)
  end

  def filtered(scope) = Tasks::Filter.call(scope, params, user: current_user)

  def listing(scope)
    order = SORTS.fetch(params[:sort], SORTS["number"])
    scope = scope.joins(:task_status) if order.include?("task_statuses") && scope.joins_values.exclude?(:task_status)
    scope.includes(:project, :task_status, :task_category, :labels, { assignees: :avatar_attachment }, { parent: :project }).order(Arel.sql(order))
  end

  def task_params
    permitted = params.expect(task: [ :title, :description, :task_status_id, :task_category_id, :epic_id, :sprint_id, :task_type, :priority, :start_date, :due_date,
                                                                              :hours_required, :parent_key, :reporter_id, { label_ids: [], assignee_ids: [] } ])
    restrict_reporter(permitted)
    if permitted.key?(:assignee_ids)
      if policy(@task || Task.new(project: @project)).assign?
        members = @project.project_memberships.pluck(:user_id)
        permitted[:assignee_ids] = permitted[:assignee_ids].reject(&:blank?).map(&:to_i) & members
      else
        permitted.delete(:assignee_ids)
      end
    end
    permitted[:label_ids] = permitted[:label_ids].reject(&:blank?) if permitted.key?(:label_ids)
    permitted
  end

  # The reporter can be chosen by people who may assign work, and only from the project's members (or themselves).
  def restrict_reporter(permitted)
    return unless permitted.key?(:reporter_id)

    allowed = policy(@task || Task.new(project: @project)).assign? && (@project.project_memberships.pluck(:user_id) + [ current_user.id ]).include?(permitted[:reporter_id].to_i)
    permitted.delete(:reporter_id) unless allowed
  end

  # One task of a bulk assignment. Returns :assigned, :already, :no_permission or :not_member.
  def assign_in_bulk(task, user)
    return :no_permission unless policy(task).assign?
    return :already if task.task_assignees.exists?(user_id: user.id)
    return :not_member unless project_member_for_bulk?(task.project, user)

    before = task.assignee_ids.sort
    return :not_member unless TaskAssignee.create(task: task, user: user).persisted?

    names = ->(ids) { User.where(id: ids).map(&:full_name) }
    Activities::Record.call(trackable: task, action: "assignees_changed", previous: { assignees: names.call(before) }, current: { assignees: names.call(before + [ user.id ]) })
    :assigned
  end

  # Assignees must belong to the project; people who may manage its members can add the person on the way ("Add to project").
  def project_member_for_bulk?(project, user)
    return true if project.project_memberships.exists?(user_id: user.id)
    return false unless params[:add_to_project] == "1" && policy(project).manage_members?

    membership = project.project_memberships.new(user: user, project_role: "member")
    return false unless membership.save

    Activities::Record.call(trackable: project, action: "member_added", current: { user: user.full_name, role: membership.project_role })
    true
  end

  def bulk_assign_flash(result, user)
    skipped = []
    skipped << "#{result[:already]} already assigned to #{user.full_name}" if result[:already].positive?
    skipped << "#{result[:not_member]} skipped because #{user.full_name} is not a member of the project (tick \"Add to project\" to add them)" if result[:not_member].positive?
    skipped << "#{result[:no_permission]} skipped (no permission to assign)" if result[:no_permission].positive?
    flash = {}
    flash[:notice] = "#{result[:assigned]} task#{'s' if result[:assigned] != 1} assigned to #{user.full_name}." if result[:assigned].positive?
    flash[:alert] = "#{skipped.to_sentence.capitalize}." if skipped.any?
    flash
  end

  def record_assignment_change(before)
    after = @task.reload.assignee_ids.sort
    return if before == after

    names = ->(ids) { User.where(id: ids).map(&:full_name) }
    Activities::Record.call(trackable: @task, action: "assignees_changed", previous: { assignees: names.call(before) }, current: { assignees: names.call(after) })
  end
end
