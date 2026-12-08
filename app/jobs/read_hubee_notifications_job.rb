class ReadHubEENotificationsJob < ApplicationJob
  queue_as :default

  retry_on HubEE::Api::Error, wait: :polynomially_longer, attempts: 8

  def perform(items_count: 100)
    notifications = HubEE::Api.session.notifications(items_count:).body
    refusals = []
    notifications.each do |notification|
      ProcessHubEENotification.call(notification:)
    rescue HubEE::Api::Refused => refusal
      refusals << refusal
    end

    raise refusals.first if refusals.any?

    ReadHubEENotificationsJob.perform_later if notifications.size == items_count
  end
end
