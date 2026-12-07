RSpec.describe SyncServedCommunesJob, type: :job do
  describe "#perform" do
    subject(:perform) { described_class.perform_now }

    let!(:brest_metropole) { create(:collectivity, name: "BREST METROPOLE", siret: "24290031400012", code_cog: "29019", departement: "29") }

    context "when geo.api lists the communes" do
      before { stub_geo_api_communes }

      it "serves Bohars and Guipavas by BREST METROPOLE, from geo.api's list" do
        perform

        expect(brest_metropole.served_communes.order(:code_cog).pluck(:name, :postal_codes)).to eq([["Bohars", ["29820"]], ["Guipavas", ["29490"]]])
      end
    end

    context "when given one collectivité, as one is created or moves" do
      subject(:perform) { described_class.perform_now(brest_metropole) }

      let!(:commune_de_bohars) { create(:collectivity, name: "COMMUNE DE BOHARS", siret: "21290011200013", code_cog: "29011", departement: "29") }

      before do
        stub_geo_api_communes
        create(:served_commune, collectivity: commune_de_bohars, code_cog: "29011", name: "Bohars")
        create(:served_commune, collectivity: brest_metropole, code_cog: "29232", name: "Quimper")
      end

      it "computes its communes and leaves the other collectivités' communes as they are", :aggregate_failures do
        perform

        expect(brest_metropole.served_communes.order(:code_cog).pluck(:name)).to eq(["Bohars", "Guipavas"])
        expect(commune_de_bohars.served_communes.pluck(:name)).to eq(["Bohars"])
      end
    end

    context "when geo.api answers with an error page" do
      before do
        create(:served_commune, collectivity: brest_metropole)
        stub_geo_api_communes(status: 502, body: "<html><body>502 Bad Gateway</body></html>")
      end

      it "fails, so GoodJob shows it failed, and keeps the communes already served", :aggregate_failures do
        expect { perform }.to raise_error(Faraday::ServerError)

        expect(brest_metropole.served_communes.count).to eq(1)
      end
    end
  end
end
