class AddFirstStatusAtToShipments < ActiveRecord::Migration[8.1]
  def up
    add_column :shipments, :first_status_at, :datetime

    execute <<~SQL.squish
      UPDATE shipments
      SET first_status_at = created_at
      WHERE hubee_status <> 'pending'
    SQL
  end

  def down
    remove_column :shipments, :first_status_at
  end
end
