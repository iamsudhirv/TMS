module Projects
  # Once a project has tasks its completion percentage is derived from them.
  class Progress
    def self.call(project) = new(project).call

    def initialize(project) = @project = project

    def call
      return unless @project&.persisted? && Project.exists?(@project.id)

      total = Task.where(project_id: @project.id).count
      return if total.zero?

      done = Task.where(project_id: @project.id).done.count
      percentage = (done * 100.0 / total).round
      Project.where(id: @project.id).update_all(completion_percentage: percentage) if percentage != @project.completion_percentage
      @project.completion_percentage = percentage
      @project.clear_attribute_changes([ :completion_percentage ])
    end
  end
end
