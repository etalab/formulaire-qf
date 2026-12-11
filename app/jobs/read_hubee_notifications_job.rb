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
    return if notifications.size < items_count

    ReadHubEENotificationsJob.perform_later if notifications.any? { |notification| HubEE::Notification.new(notification).formulaire_qf? }
  end
end
