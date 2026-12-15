describe SetupCurrentData, type: :interactor do
  describe ".call" do
    subject(:call) { described_class.call(session: session, params: params) }

    let(:collectivity) { create(:collectivity) }
    let(:session) { {"portals" => {collectivity.siret => {"external_id" => "12345", "redirect_uri" => "https://parents.logiciel-enfance.fr/majastres"}}, "parent" => {"quotient_familial" => {collectivity.siret => {"quotient_familial" => 2550}}}} }
    let(:params) { {collectivity_id: collectivity.siret} }

    before do
      Current.user = nil
      Current.pivot_identity = nil
      Current.original_pivot_identity = nil
      Current.quotient_familial = nil
      Current.collectivity = nil
      Current.external_id = nil
      Current.redirect_uri = nil
    end

    it "sets up current data" do
      expect { call }.not_to raise_error
    end

    it "sets up the current user" do
      expect { call }.to change { Current.user }.from(nil).to(instance_of(User))
    end

    it "sets up the current quotient familial" do
      expect { call }.to change { Current.quotient_familial }.from(nil).to({"quotient_familial" => 2550})
    end

    it "sets up the current collectivity" do
      expect { call }.to change { Current.collectivity }.from(nil).to(collectivity)
    end

    it "sets up the current external id" do
      expect { call }.to change { Current.external_id }.from(nil).to("12345")
    end

    it "sets up the current redirect uri" do
      expect { call }.to change { Current.redirect_uri }.from(nil).to("https://parents.logiciel-enfance.fr/majastres")
    end

    context "with an http return address" do
      let(:session) { {"portals" => {collectivity.siret => {"redirect_uri" => "http://app.monespacecitoyen.fr/accueil"}}} }

      it "keeps it as the current redirect uri" do
        expect { call }.to change { Current.redirect_uri }.from(nil).to("http://app.monespacecitoyen.fr/accueil")
      end
    end

    context "with a family portal host written in capitals" do
      let(:session) { {"portals" => {collectivity.siret => {"redirect_uri" => "https://APP.MonEspaceFamille.fr/accueil"}}} }

      it "keeps it as the current redirect uri" do
        expect { call }.to change { Current.redirect_uri }.from(nil).to("https://APP.MonEspaceFamille.fr/accueil")
      end
    end

    context "with a return address that names a family portal before its real host" do
      let(:session) { {"portals" => {collectivity.siret => {"redirect_uri" => "https://app.monespacefamille.fr@exemple.com"}}} }

      it "leaves the current redirect uri empty" do
        expect { call }.not_to change { Current.redirect_uri }.from(nil)
      end
    end

    context "with a javascript return address" do
      let(:session) { {"portals" => {collectivity.siret => {"redirect_uri" => "javascript://app.monespacefamille.fr/%0aalert(1)"}}} }

      it "leaves the current redirect uri empty" do
        expect { call }.not_to change { Current.redirect_uri }.from(nil)
      end
    end

    context "with a return address that is not a URL" do
      let(:session) { {"portals" => {collectivity.siret => {"redirect_uri" => "http://exa mple.com"}}} }

      it "leaves the current redirect uri empty" do
        expect { call }.not_to change { Current.redirect_uri }.from(nil)
      end
    end

    it "sets up the current pivot identity" do
      expect { call }.to change { Current.pivot_identity }.from(nil).to(instance_of(PivotIdentity))
    end

    context "when only another collectivity's portal passed values" do
      let(:session) { {"portals" => {"21040107100019" => {"external_id" => "12345", "redirect_uri" => "https://parents.logiciel-enfance.fr/majastres"}}} }

      it "leaves the current external id empty" do
        call

        expect(Current.external_id).to be_nil
      end

      it "leaves the current redirect uri empty" do
        call

        expect(Current.redirect_uri).to be_nil
      end
    end

    context "when the quotient familial was fetched for another collectivity" do
      let(:session) { {"parent" => {"quotient_familial" => {"21040107100019" => {"quotient_familial" => 2550}}}} }

      it "leaves the current quotient familial empty" do
        call

        expect(Current.quotient_familial).to eq({})
      end
    end

    context "with a session from FranceConnect" do
      let(:france_connect_payload) { build(:france_connect_payload) }
      let(:session) { {"parent" => {"raw_info" => france_connect_payload}} }

      it "sets up the current original pivot identity" do
        expect { call }.to change { Current.original_pivot_identity }.from(nil).to(france_connect_payload.except("sub"))
      end
    end
  end
end
