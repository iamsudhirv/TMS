module Tasks
  # Copies a task (with labels and subtasks) as a fresh task in the same project.
  # Assignees, comments, attachments and dependencies are deliberately not copied.
  class Duplicate
    def self.call(...) = new(...).call

    def initialize(task:, user:)
      @task = task
      @user = user
    end

    def call
      Task.transaction { copy(@task, @task.parent, "Copy of #{@task.title}".truncate(255)) }
    end

    private

    def copy(source, parent, title)
      copy = Task.create!(
        project: source.project, parent: parent, reporter: @user, title: title, description: source.description,
        task_type: source.task_type, priority: source.priority, task_category: source.task_category,
        start_date: source.start_date, due_date: source.due_date, hours_required: source.hours_required,
        task_status: TaskStatus.default, label_ids: source.label_ids
      )
      source.subtasks.ordered.each { |child| copy(child, copy, child.title) }
      copy
    end
  end
end
