class ServedCommune < ApplicationRecord
  MIN_COMMUNES = 30_000

  class IncompleteList < StandardError; end

  belongs_to :collectivity

  def self.normalize(text)
    I18n.transliterate(text.to_s).downcase
      .gsub(/[^a-z0-9]/, " ")
      .gsub(/\bst\b/, "saint")
      .gsub(/\bste\b/, "sainte")
      .squish
  end

  def self.sync(communes, collectivities = Collectivity.all)
    raise IncompleteList, "geo.api listed #{communes.size} communes, fewer than #{MIN_COMMUNES}: the list may be cut off" if communes.size < MIN_COMMUNES

    by_code = communes.index_by { |commune| commune["code"] }
    by_epci = communes.group_by { |commune| commune["codeEpci"] }
    rows = collectivities.flat_map do |collectivity|
      [by_code[collectivity.code_cog], *by_epci[collectivity.siret.first(9)]]
        .compact
        .uniq { |commune| commune["code"] }
        .map do |commune|
          {
            collectivity_id: collectivity.id,
            code_cog: commune["code"],
            name: commune["nom"],
            postal_codes: commune["codesPostaux"] || [],
            search_name: normalize(commune["nom"]),
          }
        end
    end

    transaction do
      where(collectivity: collectivities).delete_all
      insert_all!(rows) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
