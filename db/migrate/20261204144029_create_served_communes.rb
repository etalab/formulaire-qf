class CreateServedCommunes < ActiveRecord::Migration[8.1]
  def change
    create_table :served_communes do |t|
      t.references :collectivity, null: false, foreign_key: true, index: false
      t.string :code_cog, null: false
      t.string :name, null: false
      t.string :postal_codes, array: true, null: false, default: []
      t.string :search_name, null: false
      t.timestamps
      t.index [:collectivity_id, :code_cog], unique: true
    end
  end
end
