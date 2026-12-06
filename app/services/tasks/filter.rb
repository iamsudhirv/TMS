module Tasks
  # The task list filters (search, status, priority, assignee, …) shared by the list page and CSV exports.
  class Filter
    def self.call(scope, params, user:) = new(scope, params, user).call

    def initialize(scope, params, user)
      @scope = scope
      @params = params.respond_to?(:with_indifferent_access) ? params.with_indifferent_access : params
      @user = user
    end

    def call
      scope = @scope
      scope = scope.where("tasks.title ILIKE :q OR tasks.number::text = :n", q: "%#{Task.sanitize_sql_like(@params[:q])}%", n: @params[:q].to_s.sub(/\A.*-/, "")) if @params[:q].present?
      scope = scope.where(task_status_id: @params[:status]) if @params[:status].present?
      scope = scope.where(priority: @params[:priority]) if @params[:priority].to_s.in?(Task::PRIORITIES)
      scope = scope.where(task_type: @params[:type]) if @params[:type].to_s.in?(Task::TYPES)
      scope = scope.where(task_category_id: @params[:category]) if @params[:category].present?
      scope = filter_epic(scope)
      scope = filter_sprint(scope)
      scope = scope.where(id: TaskLabel.where(label_id: @params[:label]).select(:task_id)) if @params[:label].present?
      scope = assignee(scope)
      state(scope)
    end

    private

    def filter_sprint(scope)
      case @params[:sprint].to_s
      when "" then scope
      when "none" then scope.where(sprint_id: nil)
      else scope.where(sprint_id: @params[:sprint])
      end
    end

    def filter_epic(scope)
      case @params[:epic].to_s
      when "" then scope
      when "none" then scope.where(epic_id: nil)
      else scope.where(epic_id: @params[:epic])
      end
    end

    def assignee(scope)
      case @params[:assignee].to_s
      when "me" then scope.where(id: TaskAssignee.where(user_id: @user.id).select(:task_id))
      when "none" then scope.where.not(id: TaskAssignee.select(:task_id))
      when /\A\d+\z/ then scope.where(id: TaskAssignee.where(user_id: @params[:assignee]).select(:task_id))
      else scope
      end
    end

    def state(scope)
      case @params[:state].to_s
      when "open" then scope.open
      when "done" then scope.done
      when "overdue" then scope.overdue
      else scope
      end
    end
  end
end
