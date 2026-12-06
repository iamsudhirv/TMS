class CreateEpics < ActiveRecord::Migration[8.1]
  def change
    create_table :epics do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.text :description
      t.string :color, null: false, default: "indigo"
      t.string :status, null: false, default: "open"
      t.date :start_date
      t.date :due_date
      t.timestamps
      t.index %i[project_id name], unique: true
      t.check_constraint "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "epics_dates_order"
    end
    add_reference :tasks, :epic, foreign_key: { on_delete: :nullify }, index: true
  end
end
