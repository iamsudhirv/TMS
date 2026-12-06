class CreateTasks < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :task_sequence, :integer, null: false, default: 0

    create_table :task_statuses do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.string :category, null: false, default: "todo"
      t.string :color, null: false, default: "slate"
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :task_statuses, [ :organization_id, :name ], unique: true

    create_table :task_categories do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.string :color, null: false, default: "mint"
      t.timestamps
    end
    add_index :task_categories, [ :organization_id, :name ], unique: true

    create_table :labels do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.string :color, null: false, default: "sky"
      t.timestamps
    end
    add_index :labels, [ :organization_id, :name ], unique: true

    create_table :tasks do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.references :parent, foreign_key: { to_table: :tasks }
      t.references :reporter, null: false, foreign_key: { to_table: :users }
      t.references :task_status, null: false, foreign_key: true
      t.references :task_category, foreign_key: true
      t.integer :number, null: false
      t.string :title, null: false
      t.text :description
      t.string :task_type, null: false, default: "task"
      t.string :priority, null: false, default: "medium"
      t.date :start_date
      t.date :due_date
      t.decimal :estimated_hours, precision: 10, scale: 2
      t.integer :position, null: false, default: 0
      t.datetime :completed_at
      t.timestamps
    end
    add_index :tasks, [ :project_id, :number ], unique: true
    add_index :tasks, [ :organization_id, :project_id, :task_status_id ]
    add_index :tasks, [ :organization_id, :due_date ]
    add_check_constraint :tasks, "due_date IS NULL OR start_date IS NULL OR due_date >= start_date", name: "tasks_dates_order"
    add_check_constraint :tasks, "parent_id IS NULL OR parent_id <> id", name: "tasks_not_own_parent"

    create_table :task_assignees do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :task_assignees, [ :task_id, :user_id ], unique: true

    create_table :task_labels do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :label, null: false, foreign_key: true
      t.timestamps
    end
    add_index :task_labels, [ :task_id, :label_id ], unique: true

    create_table :task_dependencies do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :depends_on, null: false, foreign_key: { to_table: :tasks }
      t.timestamps
    end
    add_index :task_dependencies, [ :task_id, :depends_on_id ], unique: true
    add_check_constraint :task_dependencies, "task_id <> depends_on_id", name: "task_dependencies_not_self"

    create_table :task_watchers do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :task_watchers, [ :task_id, :user_id ], unique: true

    create_table :comments do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :parent, foreign_key: { to_table: :comments }
      t.text :body, null: false
      t.datetime :edited_at
      t.timestamps
    end
    add_index :comments, [ :task_id, :created_at ]

    create_table :comment_mentions do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :comment, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.timestamps
    end
    add_index :comment_mentions, [ :comment_id, :user_id ], unique: true
  end
end
