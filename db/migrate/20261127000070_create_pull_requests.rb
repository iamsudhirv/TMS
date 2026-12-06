class CreatePullRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :pull_requests do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :task, null: false, foreign_key: true
      t.references :added_by, null: false, foreign_key: { to_table: :users }
      t.string :url, null: false, limit: 2048
      t.string :title, limit: 200
      t.string :provider, null: false, default: "other"
      t.timestamps
    end
    add_index :pull_requests, [ :task_id, :url ], unique: true
  end
end
