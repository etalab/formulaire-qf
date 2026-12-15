describe "Return address from a collectivité portal" do
  let(:shipment) { create(:shipment) }
  let(:collectivity) { shipment.collectivity }

  def confirmation_page_after_portal_entry(redirect_uri)
    get "/collectivites/#{collectivity.siret}/me_connecter", params: {redirect_uri: redirect_uri}
    get "/collectivites/#{collectivity.siret}/confirmation/#{shipment.reference}"
    response.body
  end

  it "keeps the button towards an https family portal" do
    expect(confirmation_page_after_portal_entry("https://app.monespacefamille.fr/accueil")).to include('href="https://app.monespacefamille.fr/accueil"', "Retourner sur le site de ma collectivité")
  end

  it "keeps the button towards an http family portal" do
    expect(confirmation_page_after_portal_entry("http://parents.logiciel-enfance.fr/accueil")).to include('href="http://parents.logiciel-enfance.fr/accueil"', "Retourner sur le site de ma collectivité")
  end

  it "drops a return address off the family portals and its button" do
    expect(confirmation_page_after_portal_entry("https://exemple.com")).not_to include("exemple.com", "Retourner sur le site de ma collectivité")
  end

  it "drops a javascript return address and its button" do
    expect(confirmation_page_after_portal_entry("javascript://app.monespacefamille.fr/%0aalert(1)")).not_to include("javascript:", "Retourner sur le site de ma collectivité")
  end

  it "drops a return address that is not a URL and its button" do
    expect(confirmation_page_after_portal_entry("http://exa mple.com")).not_to include("exa mple", "Retourner sur le site de ma collectivité")
  end
end

describe "A collectivité address with a page name in place of the SIRET" do
  %w[me_connecter sans_france_connect envoyer_mes_donnees erreur].each do |page|
    it "shows the list with no message for /collectivites/#{page}" do
      get "/collectivites/#{page}"

      expect(response).to redirect_to("/collectivites")
      follow_redirect!
      expect(response.body).not_to include("Collectivité non trouvée")
    end
  end

  it "keeps the message for any other value" do
    get "/collectivites/00000000000000"
    follow_redirect!

    expect(response.body).to include("Collectivité non trouvée")
  end
end

describe "Address named after a collectivité's QR code file" do
  let(:collectivity) { create(:collectivity, name: "Aiffres") }

  %w[jpg png].each do |extension|
    it "opens the collectivité page from QRCode_<siret>.#{extension}" do
      get "/collectivites/QRCode_#{collectivity.siret}.#{extension}"

      expect(response).to redirect_to("/collectivites/#{collectivity.siret}")
      follow_redirect!
      expect(response.body).to include("Aiffres")
    end
  end
end

describe "Dossier number and return link from a collectivité portal" do
  let(:collectivity) { create(:collectivity) }

  it "keeps the stored return link when only a new dossier number is given" do
    get "/collectivites/#{collectivity.siret}/me_connecter", params: {external_id: "12345", redirect_uri: "https://app.monespacefamille.fr/accueil"}
    get "/collectivites/#{collectivity.siret}/me_connecter", params: {external_id: "67890", redirect_uri: ""}

    expect(session["portals"]).to eq(collectivity.siret => {"external_id" => "67890", "redirect_uri" => "https://app.monespacefamille.fr/accueil"})
  end

  it "drops keys other than the dossier number and the return link" do
    get "/collectivites/#{collectivity.siret}/me_connecter", params: {external_id: "12345", quotient_familial: "2550"}

    expect(session["portals"]).to eq(collectivity.siret => {"external_id" => "12345"})
  end

  it "leaves the session without portals when no portal value is given" do
    get "/collectivites/#{collectivity.siret}/me_connecter"

    expect(session).not_to have_key("portals")
  end
end
