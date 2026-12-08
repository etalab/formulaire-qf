class MonthlyShipmentCount < ApplicationRecord
  belongs_to :collectivity

  def self.add(shipments)
    wait_for_running_purge
    counts = shipments.group(:collectivity_id, Shipment::PARIS_MONTH, :hubee_status).count
    rows = counts.map { |(collectivity_id, month, hubee_status), total| {collectivity_id:, month:, hubee_status:, total:} }
    upsert_all(rows, unique_by: %i[collectivity_id month hubee_status], on_duplicate: Arel.sql("total = monthly_shipment_counts.total + EXCLUDED.total")) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.by_month
    joins(:collectivity).merge(Collectivity.real).group(:month).sum(:total)
  end

  def self.wait_for_running_purge
    connection.execute("LOCK TABLE monthly_shipment_counts IN EXCLUSIVE MODE")
  end
  private_class_method :wait_for_running_purge
end
