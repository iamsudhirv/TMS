class CreateSprints < ActiveRecord::Migration[8.1]
  def change
    create_table :sprints do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.text :goal
      t.date :start_date, null: false
      t.date :end_date, null: false
      t.string :state, null: false, default: "planned"
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps
      t.index %i[project_id name], unique: true
      t.index :project_id, unique: true, where: "state = 'active'", name: "index_sprints_one_active_per_project"
      t.check_constraint "end_date >= start_date", name: "sprints_dates_order"
      t.check_constraint "state IN ('planned', 'active', 'completed')", name: "sprints_state_valid"
    end
    add_reference :tasks, :sprint, foreign_key: { on_delete: :nullify }, index: true
  end
end
