class ProcessHubEENotification < BaseInteractor
  def call
    return unless notification.formulaire_qf?

    return if notification.new_folder?

    return if event.error?

    return unless event.sent? && event.status_update?

    touch_recipient if shipment.nil? && event.processable?

    if event.final_status?
      close unless shipment&.closed?
    elsif event.processable?
      shipment&.update_hubee_status!(event.case_new_status) unless shipment&.final?
    end

    session.update_event(id: notification.event_id, case_id: notification.case_id)
  end

  after do
    # The /notifications queue is shared by every processCode of the OSL:
    # deleting foreign notifications would destroy them for their consumer.
    session.delete_notification(notification_id: notification.id) if notification.formulaire_qf?
  end

  private

  def touch_recipient
    recipient_siret = hubee_case&.dig("recipient", "companyRegister")
    Collectivity.where(siret: recipient_siret).touch_all(:last_status_at) # rubocop:disable Rails/SkipsModelValidations
  end

  def close
    close_case unless shipment&.final?
    shipment&.update_hubee_status!(event.case_new_status)
    close_folder
  rescue HubEE::Api::Refused => refusal
    raise unless event.stale?

    give_up(refusal)
  end

  def give_up(refusal)
    folder_id = shipment&.hubee_folder_id
    left_open = if shipment&.final?
      %w[folder]
    elsif last_try_to_close_folder
      %w[case]
    else
      %w[case folder]
    end

    Sentry.capture_message(
      "HubEE still refuses to close the #{left_open.join(" and ")} of a shipment 24 h after its final status: close it by hand in HubEE",
      fingerprint: ["hubee-close-given-up", shipment&.id || notification.case_id],
      extra: {reference: shipment&.reference, case_id: notification.case_id, folder_id:, hubee_code: refusal.code}
    )
    shipment&.update_hubee_status!(event.case_new_status)
    shipment&.update!(hubee_folder_id: nil)
  end

  def last_try_to_close_folder
    close_folder
    true
  rescue HubEE::Api::Refused
    false
  end

  def close_case
    alert = shipment.nil? && !Shipment.hubee_ids_forgotten?(case_created_at)
    session.close_case(case_id: notification.case_id, current_status: event.case_current_status)
    return unless alert

    Sentry.capture_message(
      "No shipment found for case_id: #{notification.case_id}, cannot delete folder.",
      fingerprint: ["hubee-notification-without-shipment", notification.case_id]
    )
  end

  def close_folder
    return if shipment&.hubee_folder_id.blank?

    session.close_folder(folder_id: shipment.hubee_folder_id)
    shipment.update!(hubee_folder_id: nil)
  end

  def case_created_at
    Time.zone.parse(hubee_case["createDateTime"].to_s) if hubee_case
  end

  def event
    @event ||= HubEE::Event.new(session.event(id: notification.event_id, case_id: notification.case_id).body)
  end

  def hubee_case
    return @hubee_case if defined?(@hubee_case)

    @hubee_case = session.read_case(case_id: notification.case_id)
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
