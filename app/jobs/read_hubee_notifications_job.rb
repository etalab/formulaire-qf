class ReadHubEENotificationsJob < ApplicationJob
  queue_as :default

  retry_on HubEE::Api::Error, wait: :polynomially_longer, attempts: 8

  def perform(items_count: 100)
    notifications = HubEE::Api.session.notifications(items_count:).body
    failures = []
    notifications.each do |notification|
      ProcessHubEENotification.call(notification:)
    rescue HubEE::Api::Refused => refusal
      failures << refusal
    rescue HubEE::Api::Error => error
      Sentry.capture_exception(error)
      failures << error
    end

    raise failures.first if failures.any?
    return if notifications.size < items_count

    if notifications.any? { |notification| HubEE::Notification.new(notification).formulaire_qf? }
      ReadHubEENotificationsJob.perform_later
    else
      Sentry.capture_message(
        "HubEE: a full page of the notification queue holds none of ours: ours behind it wait until its démarche deletes its own",
        fingerprint: ["hubee-notifications-page-without-ours"],
        extra: {process_codes: notifications.map { HubEE::Notification.new(it).process_code }.tally}
      )
    end
  end
end
