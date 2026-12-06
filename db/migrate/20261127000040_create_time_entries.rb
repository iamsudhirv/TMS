class CreateTimeEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :time_entries do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.datetime :started_at, null: false
      t.datetime :ended_at
      t.integer :minutes
      t.string :note
      t.string :source, null: false, default: "manual"
      t.timestamps
    end
    add_index :time_entries, [ :organization_id, :user_id, :started_at ]
    add_index :time_entries, [ :organization_id, :project_id, :started_at ]
    # A person can only have one running timer at a time.
    add_index :time_entries, :user_id, unique: true, where: "ended_at IS NULL", name: "index_time_entries_one_running_per_user"
    add_check_constraint :time_entries, "minutes IS NULL OR minutes >= 0", name: "time_entries_minutes_positive"
    add_check_constraint :time_entries, "ended_at IS NULL OR ended_at >= started_at", name: "time_entries_end_after_start"
  end
end
