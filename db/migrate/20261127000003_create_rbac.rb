class CreateRbac < ActiveRecord::Migration[8.1]
  def change
    create_table :permissions do |t|
      t.string :key, null: false
      t.string :resource, null: false
      t.string :description
      t.timestamps
    end
    add_index :permissions, :key, unique: true

    create_table :roles do |t|
      t.references :organization, foreign_key: true # NULL => system role
      t.string :name, null: false
      t.string :key, null: false
      t.text :description
      t.boolean :system, null: false, default: false
      t.integer :rank, null: false, default: 100
      t.timestamps
    end
    add_index :roles, [ :organization_id, :key ], unique: true, where: "organization_id IS NOT NULL", name: "index_roles_on_org_and_key"
    add_index :roles, :key, unique: true, where: "organization_id IS NULL", name: "index_roles_on_system_key"

    create_table :role_permissions do |t|
      t.references :role, null: false, foreign_key: true
      t.references :permission, null: false, foreign_key: true
      t.timestamps
    end
    add_index :role_permissions, [ :role_id, :permission_id ], unique: true

    create_table :memberships do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :role, null: false, foreign_key: true
      t.string :status, null: false, default: "active"
      t.datetime :joined_at
      t.timestamps
    end
    add_index :memberships, [ :organization_id, :user_id ], unique: true
    add_index :memberships, [ :organization_id, :status ]

    create_table :invitations do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :role, null: false, foreign_key: true
      t.references :invited_by, null: false, foreign_key: { to_table: :users }
      t.string :email, null: false
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :accepted_at
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :invitations, :token_digest, unique: true
    execute "CREATE INDEX index_invitations_on_org_and_lower_email ON invitations (organization_id, lower(email))"

    create_table :activity_logs do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :user, foreign_key: true
      t.string :trackable_type, null: false
      t.bigint :trackable_id, null: false
      t.string :action, null: false
      t.jsonb :previous_values, null: false, default: {}
      t.jsonb :new_values, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false
    end
    add_index :activity_logs, [ :organization_id, :created_at ]
    add_index :activity_logs, [ :trackable_type, :trackable_id, :created_at ], name: "index_activity_logs_on_trackable"
  end
end
