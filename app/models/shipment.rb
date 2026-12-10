class Shipment < ApplicationRecord
  enum :hubee_status, {pending: "pending", sent: "sent", si_received: "si_received", in_progress: "in_progress", done: "done", refused: "refused"}
  validates :reference, presence: true, uniqueness: true, length: {is: 13}
  after_initialize :affect_reference

  belongs_to :collectivity

  HUBEE_IDS_KEPT = 30.days
  KEPT = 90.days

  SERIES_DELAY = 7.days
  SERIES_LENGTH = 10
  SERIES_COLLECTIVITIES = 3

  PARIS_MONTH = Arel.sql("DATE_TRUNC('month', shipments.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Europe/Paris')::date")

  def self.monthly_counts
    finished_months = joins(:collectivity).merge(Collectivity.real)
      .where(created_at: ...Time.current.beginning_of_month)
      .group(PARIS_MONTH)
      .count

    finished_months.merge(MonthlyShipmentCount.by_month) { |_month, live, archived| live + archived }.sort.reverse.to_h
  end

  def self.pending_series
    rows = joins(:collectivity).merge(Collectivity.real)
      .where(created_at: ...SERIES_DELAY.ago)
      .order(:created_at, :id)
      .pluck(:created_at, :collectivity_id, :first_status_at)

    pending_after_delay = ->((sent_at, _, first_status_at)) { first_status_at.nil? || first_status_at > sent_at + SERIES_DELAY }
    runs = rows.chunk_while { |row, next_row| pending_after_delay.call(row) && pending_after_delay.call(next_row) }

    runs.filter_map do |run|
      started_at = run.first.first
      collectivity_ids = run.map(&:second).uniq
      started_at..run.last.first if started_at >= Collectivity::SILENCE.ago && run.size >= SERIES_LENGTH && collectivity_ids.size >= SERIES_COLLECTIVITIES
    end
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
    expired = where(created_at: ...KEPT.ago)

    transaction do
      MonthlyShipmentCount.add(expired)
      expired.delete_all
    end
  end

  def closed?
    final? && hubee_folder_id.nil?
  end

  def update_hubee_status!(status)
    self.first_status_at ||= Time.current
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
