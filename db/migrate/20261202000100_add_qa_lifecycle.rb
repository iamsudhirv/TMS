class AddQaLifecycle < ActiveRecord::Migration[8.1]
  def change
    add_column :time_entries, :phase, :string, null: false, default: "dev"
    add_check_constraint :time_entries, "phase IN ('dev', 'qa')", name: "time_entries_phase_valid"
    add_index :time_entries, %i[task_id phase]

    add_column :tasks, :qa_hours_required, :decimal, precision: 10, scale: 2
    add_reference :tasks, :qa_assignee, foreign_key: { to_table: :users, on_delete: :nullify }, index: true
    add_column :tasks, :qa_assigned_at, :datetime
    add_column :tasks, :qa_result, :string
    add_column :tasks, :qa_completed_at, :datetime
  end
end
