class CreateNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :notifications do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :recipient, null: false, foreign_key: { to_table: :users }
      t.references :actor, foreign_key: { to_table: :users }
      t.references :task, foreign_key: true
      t.string :kind, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :read_at
      t.datetime :emailed_at
      t.timestamps
    end
    add_index :notifications, [ :recipient_id, :read_at ]
    add_index :notifications, [ :recipient_id, :created_at ]
    add_index :notifications, [ :task_id, :recipient_id, :kind, :created_at ], name: "index_notifications_for_reminder_dedupe"
  end
end
