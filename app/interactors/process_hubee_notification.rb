class ProcessHubEENotification < BaseInteractor
  def call
    return unless notification.formulaire_qf?

    return if notification.new_folder?

    return if event.error?

    return unless event.sent? && event.status_update?

    if event.processable? && !shipment&.closed?
      close_case if event.final_status?
      shipment&.update_hubee_status!(event.case_new_status)
    end

    session.update_event(id: notification.event_id, case_id: notification.case_id)
  end

  after do
    # The /notifications queue is shared by every processCode of the OSL:
    # deleting foreign notifications would destroy them for their consumer.
    session.delete_notification(notification_id: notification.id) if notification.formulaire_qf?
  end

  private

  def close_case
    session.close(case_id: notification.case_id, current_status: event.case_current_status, folder_id: shipment&.hubee_folder_id)
    return if shipment

    Sentry.capture_message(
      "No shipment found for case_id: #{notification.case_id}, cannot delete folder.",
      fingerprint: ["hubee-notification-without-shipment", notification.case_id]
    )
  end

  def event
    @event ||= HubEE::Event.new(session.event(id: notification.event_id, case_id: notification.case_id).body)
  end

  def notification
    @notification ||= HubEE::Notification.new(context.notification)
  end

  def session
    @session ||= HubEE::Api.session
  end

  def shipment
    return @shipment if defined?(@shipment)

    @shipment = Shipment.find_by(hubee_case_id: notification.case_id)
  end
end
