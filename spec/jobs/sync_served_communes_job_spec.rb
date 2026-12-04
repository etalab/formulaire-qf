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
