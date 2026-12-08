class AddLastStatusAtToCollectivities < ActiveRecord::Migration[8.1]
  def up
    add_column :collectivities, :last_status_at, :datetime

    execute <<~SQL.squish
      UPDATE collectivities
      SET last_status_at = latest.updated_at
      FROM (
        SELECT collectivity_id, MAX(updated_at) AS updated_at
        FROM shipments
        WHERE hubee_status <> 'pending'
        GROUP BY collectivity_id
      ) latest
      WHERE latest.collectivity_id = collectivities.id
    SQL
  end

  def down
    remove_column :collectivities, :last_status_at
  end
end
