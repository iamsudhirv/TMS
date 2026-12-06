class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    create_table :uploads do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      # The staged file. Nullified (not blocked) if the blob is purged, e.g. after a failed check.
      t.references :blob, foreign_key: { to_table: :active_storage_blobs, on_delete: :nullify }
      t.string :target_type, null: false
      t.bigint :target_id, null: false
      t.string :attachment_name, null: false
      t.string :filename, null: false
      t.bigint :byte_size, null: false, default: 0
      t.string :status, null: false, default: "queued"
      t.string :error
      t.datetime :finished_at
      t.timestamps
    end
    add_index :uploads, [ :target_type, :target_id, :status ]
    add_index :uploads, [ :user_id, :status ]
  end
end
