class AlertPendingShipmentsJob < ApplicationJob
  queue_as :default

  def perform
    Collectivity.silent.find_each do |collectivity|
      Sentry.capture_message(
        "HubEE: no status from #{collectivity.name} (SIRET #{collectivity.siret}) for #{Collectivity::SILENCE.inspect}",
        fingerprint: ["hubee-collectivity-without-status", collectivity.id.to_s, collectivity.last_status_at.to_s]
      )
    end
  end
end
