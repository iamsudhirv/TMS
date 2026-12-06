class CreateOrganizations < ActiveRecord::Migration[8.1]
  def change
    create_table :organizations do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :industry
      t.string :contact_email
      t.string :contact_phone
      t.string :website
      t.string :address
      t.string :time_zone, null: false, default: "UTC"
      t.string :date_format, null: false, default: "%d %b %Y"
      t.integer :working_days, array: true, null: false, default: [ 1, 2, 3, 4, 5 ]
      t.time :working_hours_start, null: false, default: "09:00"
      t.time :working_hours_end, null: false, default: "17:00"
      t.jsonb :settings, null: false, default: {}
      t.string :status, null: false, default: "active"
      t.datetime :suspended_at
      t.datetime :discarded_at
      t.timestamps
    end
    add_index :organizations, :slug, unique: true
    add_index :organizations, :status
  end
end
