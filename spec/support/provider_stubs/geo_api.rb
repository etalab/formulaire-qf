require_relative "../provider_stubs"

module ProviderStubs::GeoApi
  BOHARS = {"nom" => "Bohars", "code" => "29011", "codesPostaux" => ["29820"], "codeEpci" => "242900314"}.freeze
  GUIPAVAS = {"nom" => "Guipavas", "code" => "29075", "codesPostaux" => ["29490"], "codeEpci" => "242900314"}.freeze
  MAJASTRES = {"nom" => "Majastres", "code" => "04107", "codesPostaux" => ["04270"], "codeEpci" => "200067437"}.freeze
  QUIMPER = {"nom" => "Quimper", "code" => "29232", "codesPostaux" => ["29000"], "codeEpci" => "242900694"}.freeze
  ILE_DE_SEIN = {"nom" => "Île-de-Sein", "code" => "29083", "codesPostaux" => ["29990"]}.freeze

  def geo_api_communes(*communes, total: 34_969)
    filler = (communes.size...total).map do |index|
      {"nom" => "Commune #{index}", "code" => format("9%04d", index), "codesPostaux" => ["99999"], "codeEpci" => "999999999"}
    end
    communes + filler
  end

  def stub_geo_api_communes(status: 200, body: geo_api_communes(BOHARS, GUIPAVAS, MAJASTRES, ILE_DE_SEIN).to_json)
    stub_request(:get, "https://geo.api.gouv.fr/communes?fields=nom,code,codesPostaux,codeEpci").to_return(
      status:,
      headers: {"Content-Type" => "application/json"},
      body:
    )
  end
end
