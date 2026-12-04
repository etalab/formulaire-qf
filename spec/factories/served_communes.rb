FactoryBot.define do
  factory :served_commune do
    collectivity
    code_cog { "40207" }
    name { "Commune-sur-Brie" }
    postal_codes { ["40000"] }
    search_name { ServedCommune.normalize(name) }
  end
end
