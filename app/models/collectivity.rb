class Collectivity < ApplicationRecord
  TEST_SIRETS = %w[11111111111111 11111111111112].freeze
  SILENCE = 30.days

  scope :real, -> { where.not(siret: TEST_SIRETS) }
  scope :silent, -> {
    pending_since_last_status = Shipment.pending.where("collectivities.last_status_at IS NULL OR shipments.created_at > collectivities.last_status_at")
    oldest_pending_at = pending_since_last_status.where("shipments.collectivity_id = collectivities.id").select("MIN(shipments.created_at)")
    pending_again = pending_since_last_status.joins(:collectivity)
      .where(created_at: ...Shipment::SERIES_DELAY.ago)
      .where(Shipment.arel_table[:created_at].gt(oldest_pending_at.arel))
      .select(:collectivity_id)

    real.active
      .where(id: pending_since_last_status.joins(:collectivity).where(created_at: ...SILENCE.ago).select(:collectivity_id))
      .and(where(last_status_at: [nil, ...Shipment::KEPT.ago]).or(where(id: pending_again)))
  }

  enum :status, {active: "active", inactive: "inactive"}
  validates :name, :siret, :code_cog, :status, :departement, presence: true
  validates :siret, uniqueness: true
  validates :siret, siret: true, unless: -> { test_siret? }

  after_save_commit -> { SyncServedCommunesJob.perform_later(self) }, if: :saved_change_to_code_cog?

  has_many :shipments, dependent: :destroy
  has_many :monthly_shipment_counts, dependent: :delete_all
  has_many :served_communes, dependent: :delete_all

  scope :search, ->(query) {
    normalized = ServedCommune.normalize(query)
    named_ids = pluck(:id, :name).filter_map { |id, name| id if " #{ServedCommune.normalize(name)}".include?(" #{normalized}") }

    left_joins(:served_communes)
      .where(
        "' ' || served_communes.search_name LIKE :word_prefix OR :code = ANY(served_communes.postal_codes) " \
        "OR (collectivities.id IN (:named_ids) AND (served_communes.id IS NULL OR served_communes.code_cog = collectivities.code_cog))",
        word_prefix: "% #{sanitize_sql_like(normalized)}%", code: normalized.delete(" "), named_ids:
      )
      .select("collectivities.*, served_communes.name AS commune_name, served_communes.postal_codes AS commune_postal_codes")
      .order("commune_name", "collectivities.name")
  }

  def test_siret?
    TEST_SIRETS.include?(siret)
  end
end
