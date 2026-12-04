class Shipment < ApplicationRecord
  enum :hubee_status, {pending: "pending", sent: "sent", si_received: "si_received", in_progress: "in_progress", done: "done", refused: "refused"}
  validates :reference, presence: true, uniqueness: true, length: {is: 13}
  after_initialize :affect_reference

  belongs_to :collectivity

  def self.monthly_counts
    month = Arel.sql("DATE_TRUNC('month', shipments.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'Europe/Paris')::date")
    joins(:collectivity).merge(Collectivity.real)
      .where(created_at: ...Time.current.beginning_of_month)
      .group(month)
      .order(month.desc)
      .count
  end

  def closed?
    final? && hubee_folder_id.nil?
  end

  def update_hubee_status!(status)
    self.hubee_status = status.downcase
    self.hubee_folder_id = nil if final?
    save!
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

  private

  def final?
    done? || refused?
  end
end
