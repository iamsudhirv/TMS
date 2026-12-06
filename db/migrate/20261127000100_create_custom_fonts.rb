class CreateCustomFonts < ActiveRecord::Migration[8.1]
  def change
    create_table :custom_fonts do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :key, null: false
      t.string :google_family, null: false
      t.timestamps
    end
    add_index :custom_fonts, [ :organization_id, :key ], unique: true
  end
end
