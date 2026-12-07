class PurgeExpiredShipmentsJob < ApplicationJob
  queue_as :default

  def perform
    Shipment.forget_hubee_ids
    Shipment.archive_expired
  end
end
