RSpec.describe ServedCommune, type: :model do
  describe ".normalize" do
    it "finds Saint-Paul from « St-Paul », whatever the accents, case and apostrophes", :aggregate_failures do
      expect(described_class.normalize("St-Paul")).to eq(described_class.normalize("Saint-Paul"))
      expect(described_class.normalize("Ste Marie")).to eq("sainte marie")
      expect(described_class.normalize("  L'Île-d’Yeu ")).to eq("l ile d yeu")
      expect(described_class.normalize("Stenay")).to eq("stenay")
    end

    it "reads « St. » and « Ste. » as Saint and Sainte, a dot being punctuation like the others", :aggregate_failures do
      expect(described_class.normalize("St. Médard")).to eq("saint medard")
      expect(described_class.normalize("Ste.Foy")).to eq("sainte foy")
      expect(described_class.normalize("Saint-Médard, (Gironde)")).to eq("saint medard gironde")
    end
  end

  describe ".sync" do
    let!(:commune_de_bohars) { create(:collectivity, name: "COMMUNE DE BOHARS", siret: "21290011200013", code_cog: "29011", departement: "29") }
    let!(:brest_metropole) { create(:collectivity, name: "BREST METROPOLE", siret: "24290031400012", code_cog: "29019", departement: "29") }

    def served_by(collectivity)
      described_class.where(collectivity:).order(:code_cog).pluck(:code_cog, :name, :postal_codes, :search_name)
    end

    context "with the communes of geo.api" do
      before { described_class.sync(geo_api_communes(ProviderStubs::GeoApi::BOHARS, ProviderStubs::GeoApi::GUIPAVAS, ProviderStubs::GeoApi::QUIMPER)) }

      it "serves Bohars by its own commune, the seat of COMMUNE DE BOHARS" do
        expect(served_by(commune_de_bohars)).to eq([["29011", "Bohars", ["29820"], "bohars"]])
      end

      it "serves Bohars and Guipavas by BREST METROPOLE, the communauté they belong to" do
        expect(served_by(brest_metropole)).to eq([["29011", "Bohars", ["29820"], "bohars"], ["29075", "Guipavas", ["29490"], "guipavas"]])
      end

      it "stores no row for Quimper, served by no collectivité" do
        expect(described_class.where(code_cog: "29232")).to be_empty
      end
    end

    it "replaces the communes of the previous sync, as a communauté's members change" do
      described_class.sync(geo_api_communes(ProviderStubs::GeoApi::BOHARS, ProviderStubs::GeoApi::GUIPAVAS))
      described_class.sync(geo_api_communes(ProviderStubs::GeoApi::BOHARS, ProviderStubs::GeoApi::GUIPAVAS.merge("codeEpci" => "242900744")))

      expect(served_by(brest_metropole).map(&:first)).to eq(["29011"])
    end

    it "fails and keeps the rows when the list is shorter than 30 000 communes", :aggregate_failures do
      described_class.sync(geo_api_communes(ProviderStubs::GeoApi::BOHARS))

      expect { described_class.sync(geo_api_communes(ProviderStubs::GeoApi::GUIPAVAS, total: 29_999)) }.to raise_error(ServedCommune::IncompleteList)

      expect(served_by(commune_de_bohars).map(&:first)).to eq(["29011"])
    end
  end
end
