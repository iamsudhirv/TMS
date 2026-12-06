class BoardsController < ApplicationController
  CARD_LIMIT = 500

  before_action -> { TaskStatus.ensure_defaults! }

  def show
    @project = policy_scope(Project).find(params[:project_id])
    authorize @project, :show?
    scope = policy_scope(Task).where(project_id: @project.id)
    scope = scope.where(task_type: params[:type]) if params[:type].in?(Task::TYPES)
    scope = scope.where(priority: params[:priority]) if params[:priority].in?(Task::PRIORITIES)
    scope = filter_assignees(scope)
    scope = scope.where(id: TaskLabel.where(label_id: params[:label]).select(:task_id)) if params[:label].present?
    scope = scope.where(sprint_id: (params[:sprint] == "none" ? nil : params[:sprint])) if params[:sprint].present?
    scope = scope.where(epic_id: (params[:epic] == "none" ? nil : params[:epic])) if params[:epic].present?
    scope = scope.where("tasks.title ILIKE ?", "%#{Task.sanitize_sql_like(params[:q])}%") if params[:q].present?
    scope = scope.top_level if params[:subtasks] != "1"

    @statuses = TaskStatus.ordered
    @view = params[:view] == "list" ? "list" : "board"
    @list_columns = Boards::ListColumns.resolve(params, current_user)
    remember_list_columns if params.key?(:cols)
    tasks = scope.includes(*card_includes).ordered.limit(CARD_LIMIT).to_a
    @truncated = scope.count > CARD_LIMIT
    @columns = tasks.group_by(&:task_status_id)
    if @view == "list"
      order = @statuses.each_with_index.to_h { |status, i| [ status.id, i ] }
      @list_tasks = tasks.sort_by.with_index { |task, i| [ order.fetch(task.task_status_id, order.size), i ] }
      @logged_minutes = TimeEntry.where(task_id: @list_tasks.map(&:id)).group(:task_id).sum(:minutes) if @list_columns.include?("logged")
    end
    @assign_qa_task = policy_scope(Task).where(project_id: @project.id).find_by(id: flash[:assign_qa_task_id]) if flash[:assign_qa_task_id]
    @blocked_ids = TaskDependency.joins(depends_on: :task_status).where(task_id: tasks.map(&:id)).where.not(task_statuses: { category: "done" }).distinct.pluck(:task_id).to_set
    @policy = policy(Task.new(project: @project))
    @all_labels = Label.ordered
    @member_users = User.where(id: @project.project_memberships.select(:user_id)).order(:first_name, :last_name)
    @epics = policy_scope(Epic).where(project_id: @project.id).ordered
    @sprints = policy_scope(Sprint).where(project_id: @project.id).recent_first
    @active_sprint = @sprints.find(&:active?)
  end

  private

  # The board cards and the list view read different things, so each loads only what it shows.
  def card_includes
    return [ :project, :task_status, :labels, :task_category, :epic, :qa_assignee, :pull_requests, { subtasks: :task_status }, { assignees: :avatar_attachment }, { reporter: :avatar_attachment } ] if @view == "board"

    cols = @list_columns
    includes = [ :task_status, :project ]
    includes << { assignees: :avatar_attachment } if cols.include?("assignees")
    includes << { reporter: :avatar_attachment } if cols.include?("reporter")
    includes << :epic if cols.include?("epic")
    includes << :sprint if cols.include?("sprint")
    includes << :labels if cols.include?("labels")
    includes << :qa_assignee if cols.include?("qa")
    includes << :pull_requests if cols.include?("pull_requests")
    includes << :subtasks if cols.include?("subtasks")
    includes
  end

  def remember_list_columns
    return if @list_columns == current_user.preference(Boards::ListColumns::PREFERENCE)

    current_user.update_column(:preferences, current_user.preferences.merge(Boards::ListColumns::PREFERENCE => @list_columns))
  end

  # Several members at once: a card matches when any chosen member is assigned ("me" and "none" work as members too).
  def filter_assignees(scope)
    picked = (Array(params[:assignees]) + Array(params[:assignee])).map(&:to_s).compact_blank.uniq
    return scope if picked.empty?

    ids = picked.filter_map { |v| v == "me" ? current_user.id : (v.to_i if v.match?(/\A\d+\z/)) }
    assigned = TaskAssignee.where(user_id: ids).select(:task_id)
    conditions = []
    conditions << scope.where(id: assigned) if ids.any?
    conditions << scope.where.not(id: TaskAssignee.select(:task_id)) if picked.include?("none")
    conditions.reduce(:or)
  end
end
