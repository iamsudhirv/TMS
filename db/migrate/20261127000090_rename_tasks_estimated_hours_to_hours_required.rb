# How long a task takes to do. (Projects keep their own estimated_hours.)
class RenameTasksEstimatedHoursToHoursRequired < ActiveRecord::Migration[8.1]
  def change
    rename_column :tasks, :estimated_hours, :hours_required
  end
end
