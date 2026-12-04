class Collectivity < ApplicationRecord
  TEST_SIRETS = %w[11111111111111 11111111111112].freeze

  scope :real, -> { where.not(siret: TEST_SIRETS) }

  enum :status, {active: "active", inactive: "inactive"}
  validates :name, :siret, :code_cog, :status, :departement, presence: true
  validates :siret, uniqueness: true
  validates :siret, siret: true, unless: -> { test_siret? }

  after_save_commit -> { SyncServedCommunesJob.perform_later(self) }, if: :saved_change_to_code_cog?

  has_many :shipments, dependent: :destroy
  has_many :served_communes, dependent: :delete_all

  def test_siret?
    TEST_SIRETS.include?(siret)
  end
end
