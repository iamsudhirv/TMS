module Tasks
  # Moves a task to a status (column) and a position within it, keeping the column's ordering contiguous.
  class Move
    Result = Struct.new(:success?, :error, keyword_init: true)

    def self.call(...) = new(...).call

    def initialize(task:, status:, position: nil, user: Current.user)
      @task = task
      @status = status
      @position = position.presence&.to_i
      @user = user
    end

    def call
      Task.transaction do
        @task.lock!
        @task.task_status = @status
        unless @task.save
          raise ActiveRecord::Rollback, @task.errors.full_messages.to_sentence
        end

        reorder
      end
      @task.errors.any? ? Result.new(success?: false, error: @task.errors.full_messages.to_sentence) : Result.new(success?: true)
    end

    private

    def reorder
      return if @position.nil?

      siblings = Task.where(project_id: @task.project_id, task_status_id: @status.id).where.not(id: @task.id).ordered.pluck(:id)
      index = @position.clamp(0, siblings.size)
      siblings.insert(index, @task.id)
      siblings.each_with_index { |id, i| Task.where(id: id).where.not(position: i + 1).update_all(position: i + 1) }
    end
  end
end
