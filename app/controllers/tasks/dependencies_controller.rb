module Tasks
  class DependenciesController < BaseController
    before_action :set_task, only: %i[create candidates]

    # Tickets of this project that can be picked as a blocker, narrowed by what was typed (key number or title words).
    def candidates
      authorize @task, :manage_dependencies?
      scope = policy_scope(Task).where(project_id: @task.project_id).where.not(id: @task.id).where.not(id: @task.task_dependencies.select(:depends_on_id))
      query = params[:q].to_s.strip
      if query.present?
        digits = query[/(\d+)\z/, 1]
        like = "%#{Task.sanitize_sql_like(query)}%"
        scope = digits ? scope.where("tasks.title ILIKE ? OR CAST(tasks.number AS text) LIKE ?", like, "#{digits}%") : scope.where("tasks.title ILIKE ?", like)
      end
      tasks = scope.includes(:task_status).order(number: :desc).limit(15)
      code = @task.project.code
      render json: tasks.map { |t| { key: "#{code}-#{t.number}", title: t.title, status: t.task_status.name, done: t.done? } }
    end

    def create
      authorize @task, :manage_dependencies?
      key = params.expect(task_dependency: [ :depends_on_key ])[:depends_on_key].to_s.strip.upcase
      prefix, number = key.match(/\A(?:([A-Z][A-Z0-9]*)-)?(\d+)\z/)&.captures
      blocker = number && (prefix.nil? || prefix == @task.project.code) && policy_scope(Task).find_by(project_id: @task.project_id, number: number.to_i)
      return redirect_to(task_path(@task, anchor: "dependencies"), alert: "No task #{key.presence || 'with that key'} in this project.") unless blocker

      dependency = @task.task_dependencies.new(depends_on: blocker)
      if dependency.save
        Activities::Record.call(trackable: @task, action: "dependency_added", current: { depends_on: blocker.key })
        redirect_to task_path(@task, anchor: "dependencies"), notice: "#{@task.key} now depends on #{blocker.key}."
      else
        redirect_to task_path(@task, anchor: "dependencies"), alert: dependency.errors.full_messages.to_sentence
      end
    end

    def destroy
      dependency = TaskDependency.find(params[:id])
      set_task(dependency.task_id)
      authorize @task, :manage_dependencies?
      key = dependency.depends_on.key
      dependency.destroy!
      Activities::Record.call(trackable: @task, action: "dependency_removed", previous: { depends_on: key })
      redirect_to task_path(@task, anchor: "dependencies"), notice: "Dependency removed."
    end
  end
end
