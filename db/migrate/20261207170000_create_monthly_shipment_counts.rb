class CreateMonthlyShipmentCounts < ActiveRecord::Migration[8.1]
  def change
    create_table :monthly_shipment_counts do |t| # rubocop:disable Rails/CreateTableWithTimestamps -- a row's creation time would date a parent's shipment to the hour
      t.references :collectivity, null: false, foreign_key: true, index: false
      t.date :month, null: false
      t.string :hubee_status, null: false
      t.integer :total, null: false
      t.index [:collectivity_id, :month, :hubee_status], unique: true
    end
  end
end
