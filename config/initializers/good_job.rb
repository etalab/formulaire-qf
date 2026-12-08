Rails.application.configure do
  config.good_job.dashboard_default_locale = :fr
  config.good_job.enable_cron = ENV["FRONTAL"] == "true"
  config.good_job.cron = {
    populate_hubee_sandbox: {cron: "10 4 * * *", class: "PopulateHubEESandboxJob"},
    sync_served_communes: {cron: "20 4 * * *", class: "SyncServedCommunesJob"},
    process_hubee_notifications: {cron: "10 */4 * * *", class: "ReadHubEENotificationsJob"},
    sync_collectivity_statuses: {cron: "5 * * * *", class: "SyncCollectivityStatusesJob"},
    purge_expired_sessions: {cron: "0 * * * *", class: "PurgeExpiredSessionsJob"},
    purge_expired_shipments: {cron: "15 * * * *", class: "PurgeExpiredShipmentsJob"},
    alert_pending_shipments: {cron: "0 8 * * *", class: "AlertPendingShipmentsJob"},
  }
end

GoodJob::Engine.middleware.use(Rack::Auth::Basic) do |username, password|
  ActiveSupport::SecurityUtils.secure_compare(Settings.good_job.username, username) &
    ActiveSupport::SecurityUtils.secure_compare(Settings.good_job.password, password)
end
