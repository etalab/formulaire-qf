class AlertPendingShipmentsJob < ApplicationJob
  TIME_FORMAT = "%d/%m/%Y %H:%M"

  queue_as :default

  def perform
    Collectivity.silent.find_each do |collectivity|
      Sentry.capture_message(
        "HubEE: no status from #{collectivity.name} (SIRET #{collectivity.siret}) for #{Collectivity::SILENCE.inspect}",
        fingerprint: ["hubee-collectivity-without-status", collectivity.id.to_s, collectivity.last_status_at.to_s]
      )
    end

    Shipment.pending_series.each do |series|
      Sentry.capture_message(
        "HubEE: shipments in a row still pending #{Shipment::SERIES_DELAY.inspect} later, from #{series.begin.strftime(TIME_FORMAT)} to #{series.end.strftime(TIME_FORMAT)}",
        fingerprint: ["hubee-pending-series", series.begin.to_s]
      )
    end
  end
end
