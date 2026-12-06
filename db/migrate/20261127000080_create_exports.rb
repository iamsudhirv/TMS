class CreateExports < ActiveRecord::Migration[8.1]
  def change
    create_table :exports do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :status, null: false, default: "queued"
      t.jsonb :params, null: false, default: {}
      t.string :filename
      t.integer :row_count
      t.text :error
      t.datetime :started_at
      t.datetime :finished_at
      t.datetime :expires_at
      t.timestamps
    end
    add_index :exports, [ :organization_id, :user_id, :created_at ]
    add_index :exports, :expires_at
  end
end
