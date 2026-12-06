class EffortReportsController < ApplicationController
  PRESETS = { "7" => "Last 7 days", "14" => "Last 14 days (sprint)", "30" => "Last 30 days", "90" => "Last 90 days" }.freeze

  def show
    authorize :report, :show?
    @project = policy_scope(Project).find(params[:project_id]) if params[:project_id]
    authorize @project, :show? if @project

    @to = parse_date(params[:to]) || Date.current
    @from = parse_date(params[:from]) || (@to - 13)
    @from, @to = @to, @from if @from > @to
    @to = @from + 365 if (@to - @from) > 365

    tasks = policy_scope(Task)
    entries = policy_scope(TimeEntry)
    if @project
      tasks = tasks.where(project_id: @project.id)
      entries = entries.where(project_id: @project.id)
    end
    # Every member of the organization (or project) gets a row, even with no time logged; people who may only see their own time get just theirs.
    members = if policy(TimeEntry).view_all?
      @project ? User.includes(:avatar_attachment).where(id: @project.project_memberships.select(:user_id)).to_a : User.includes(:avatar_attachment).where(id: Membership.active.select(:user_id)).to_a
    else
      [ current_user ]
    end
    @sprint = policy_scope(Sprint).where(project_id: @project&.id).find_by(id: params[:sprint_id]) if @project && params[:sprint_id].present?
    if @sprint
      @from = @sprint.start_date
      @to = @sprint.end_date
      @effort = Reports::Effort.call(entries: entries, tasks: tasks.where(sprint_id: @sprint.id), from: @from, to: @to, ticket_ids: tasks.where(sprint_id: @sprint.id).pluck(:id), members: members)
    else
      @effort = Reports::Effort.call(entries: entries, tasks: tasks, from: @from, to: @to, members: members)
    end
    @sprints = policy_scope(Sprint).where(project_id: @project.id).recent_first.to_a if @project
    # Ratings and promotion advice are for people who may see everyone's work.
    if policy(TimeEntry).view_all?
      scoped_tasks = @sprint ? tasks.where(sprint_id: @sprint.id) : tasks
      @performance = Reports::Performance.call(tasks: scoped_tasks, entries: entries, from: @from, to: @to, members: members)
    end
    @scope_note = policy(TimeEntry).view_all? ? "Everyone's time" : "Your time only"
    respond_to do |format|
      format.html
      format.csv do
        return head :forbidden unless @performance

        send_data Reports::PerformanceCsv.call(@performance), filename: "team-performance-#{@from}-to-#{@to}.csv", type: "text/csv"
      end
    end
  end

  private

  def parse_date(value) = (Date.iso8601(value.to_s) rescue nil)
end
