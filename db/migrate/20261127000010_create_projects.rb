class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :project_categories do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :project_categories, [ :organization_id, :name ], unique: true

    create_table :projects do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project_manager, null: false, foreign_key: { to_table: :users }
      t.references :project_category, foreign_key: true
      t.string :name, null: false
      t.string :code, null: false
      t.text :description
      t.date :start_date
      t.date :due_date
      t.string :priority, null: false, default: "medium"
      t.string :status, null: false, default: "planning"
      t.string :visibility, null: false, default: "organization"
      t.decimal :budget, precision: 14, scale: 2
      t.decimal :estimated_hours, precision: 10, scale: 2
      t.string :department
      t.integer :completion_percentage, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :projects, [ :organization_id, :code ], unique: true
    add_index :projects, [ :organization_id, :status ]
    add_index :projects, [ :organization_id, :due_date ]
    add_check_constraint :projects, "completion_percentage BETWEEN 0 AND 100", name: "projects_completion_range"
    add_check_constraint :projects, "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "projects_dates_order"

    create_table :project_memberships do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :project_role, null: false, default: "member"
      t.timestamps
    end
    add_index :project_memberships, [ :project_id, :user_id ], unique: true

    create_table :project_tags do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :project_tags, [ :project_id, :name ], unique: true
  end
end
