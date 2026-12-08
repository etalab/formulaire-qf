class Shipment < ApplicationRecord
  enum :hubee_status, {pending: "pending", sent: "sent", si_received: "si_received", in_progress: "in_progress", done: "done", refused: "refused"}
  validates :reference, presence: true, uniqueness: true, length: {is: 13}
  after_initialize :affect_reference

  belongs_to :collectivity

  HUBEE_IDS_KEPT = 30.days

  PARIS_MONTH = Arel.sql("DATE_TRUNC('month', shipments.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Europe/Paris')::date")

  def self.monthly_counts
    finished_months = joins(:collectivity).merge(Collectivity.real)
      .where(created_at: ...Time.current.beginning_of_month)
      .group(PARIS_MONTH)
      .count

    finished_months.merge(MonthlyShipmentCount.by_month) { |_month, live, archived| live + archived }.sort.reverse.to_h
  end

  def self.forget_hubee_ids
    where.not(hubee_case_id: nil).or(where.not(hubee_folder_id: nil))
      .where(created_at: ...HUBEE_IDS_KEPT.ago)
      .update_all(hubee_case_id: nil, hubee_folder_id: nil) # rubocop:disable Rails/SkipsModelValidations
  end

  def self.hubee_ids_forgotten?(case_created_at)
    case_created_at.present? && case_created_at < HUBEE_IDS_KEPT.ago
  end

  def self.archive_expired
    expired = where(created_at: ...90.days.ago)

    transaction do
      MonthlyShipmentCount.add(expired)
      expired.delete_all
    end
  end

  def closed?
    final? && hubee_folder_id.nil?
  end

  def update_hubee_status!(status)
    transaction do
      update!(hubee_status: status.downcase)
      collectivity.touch(:last_status_at) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def final?
    done? || refused?
  end

  def affect_reference
    return if persisted?
    reference = SecureRandom.hex[0...13].upcase

    if Shipment.where(reference: reference).any?
      affect_reference
    else
      self.reference = reference
    end
  end
end
