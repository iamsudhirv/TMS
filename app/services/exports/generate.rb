module Exports
  # Builds the CSV for an Export using the permissions of the person who asked (never broader).
  class Generate
    Result = Struct.new(:csv, :filename, :rows, keyword_init: true)

    def self.call(export) = new(export).call

    def initialize(export)
      @export = export
      @user = export.user
      membership = Membership.active.find_by!(user_id: @user.id)
      @context = PolicyContext.new(@user, membership)
      @params = export.params.with_indifferent_access
    end

    def call
      case @export.kind
      when "tasks" then tasks
      when "timesheet" then timesheet
      when "mis" then mis
      else raise ArgumentError, "unknown export kind"
      end
    end

    private

    def tasks
      raise Pundit::NotAuthorizedError, "not allowed to export tasks" unless TaskPolicy.new(@context, Task).index?

      scope = TaskPolicy::Scope.new(@context, Task).resolve
      project = ProjectPolicy::Scope.new(@context, Project).resolve.find(@params[:project_id]) if @params[:project_id].present?
      scope = scope.where(project_id: project.id) if project
      scope = Tasks::Filter.call(scope, @params, user: @user).order(:number)
      Result.new(csv: Tasks::CsvExport.call(scope), filename: "#{project ? "#{project.code}-" : ''}tasks-#{Date.current}.csv", rows: scope.count)
    end

    def timesheet
      raise Pundit::NotAuthorizedError, "not allowed to export timesheets" unless TimeEntryPolicy.new(@context, TimeEntry).index?

      result = Timesheets::Query.call(context: @context, params: @params)
      entries = result.scope.recent.to_a
      Result.new(csv: TimeEntries::CsvExport.call(entries), filename: "timesheet-#{result.week_start}.csv", rows: entries.size)
    end

    def mis
      raise Pundit::NotAuthorizedError, "not allowed to export reports" unless ReportPolicy.new(@context, :report).show?

      overview = Dashboard::Overview.call(tasks: TaskPolicy::Scope.new(@context, Task).resolve, projects: ProjectPolicy::Scope.new(@context, Project).resolve,
                                          entries: TimeEntryPolicy::Scope.new(@context, TimeEntry).resolve, user: @user)
      Result.new(csv: Dashboard::CsvExport.call(overview, organization: @export.organization), filename: "mis-report-#{Date.current}.csv", rows: overview[:project_health].size + overview[:team].size)
    end
  end
end
