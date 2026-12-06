class AddSearchIndexes < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_trgm"
    # ILIKE '%term%' searches (global search, task and project filters) use these.
    add_index :tasks, :title, using: :gin, opclass: :gin_trgm_ops, name: "index_tasks_on_title_trgm"
    add_index :projects, :name, using: :gin, opclass: :gin_trgm_ops, name: "index_projects_on_name_trgm"
    add_index :comments, :body, using: :gin, opclass: :gin_trgm_ops, name: "index_comments_on_body_trgm"
    add_index :tasks, [ :organization_id, :project_id, :position ], name: "index_tasks_for_board_order"
  end
end
