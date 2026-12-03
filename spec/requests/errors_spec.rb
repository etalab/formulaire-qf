RSpec.describe "Authentication errors", type: :request do
  describe "GET /auth/failure" do
    it "sends Sentry only the error message" do
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure invalid_credentials",
        extra: {message: "invalid_credentials"}
      )

      get "/auth/failure", params: {message: "invalid_credentials", strategy: "france_connect", nom: "DUBOIS"}
    end
  end
end

RSpec.describe "Error pages", type: :request do
  around do |example|
    env_config = Rails.application.env_config
    original = env_config.slice("action_dispatch.show_exceptions", "action_dispatch.show_detailed_exceptions")
    env_config.merge!("action_dispatch.show_exceptions" => :all, "action_dispatch.show_detailed_exceptions" => false)
    example.run
  ensure
    env_config.merge!(original)
  end

  let(:collectivity) { create(:collectivity, name: "Majastres") }

  def page
    response.parsed_body
  end

  describe "a link that leads nowhere" do
    it "tells the parent that the confirmation link no longer works, and brings them back to their collectivité's page" do
      get collectivity_path(collectivity.siret)

      get collectivity_shipment_path(collectivity.siret, "INCONNU")

      expect(response).to have_http_status(:not_found)
      expect(page.at("h1").text).to eq("Ce lien ne fonctionne plus")
      expect(page.text).to include("Ce lien ne permet pas de savoir si votre quotient familial a été transmis à Majastres.")
      expect(page.at_xpath("//a[contains(., 'Recommencer la démarche')]")["href"]).to eq(collectivity_path(collectivity.siret))
      expect(page.at("title").text).to eq("Ce lien ne fonctionne plus | Quotient-familial.numerique.gouv.fr")
      expect(page.text).to include("Code de l'erreur : 404")
    end

    it "sends a parent who opened no collectivité page to the collectivités search" do
      get "/une-page-qui-n-existe-pas"

      expect(response).to have_http_status(:not_found)
      expect(page.text).to include("a été transmis à votre collectivité.")
      expect(page.at_xpath("//a[contains(., 'Recommencer la démarche')]")["href"]).to eq(collectivities_path)
    end
  end

  describe "a form left open too long" do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "tells the parent that nothing was sent to their collectivité, and brings them back to its page" do
      get collectivity_path(collectivity.siret)

      delete logout_path, params: {authenticity_token: "expired"}

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.at("h1").text).to eq("La page est restée ouverte trop longtemps")
      expect(page.text).to include("Pour protéger vos données, nous n'avons rien transmis à Majastres.")
      expect(page.text).to include("Recommencez la démarche : vous vous connecterez à nouveau avec FranceConnect, puis vous pourrez transmettre votre quotient familial.")
      expect(page.at_xpath("//a[contains(., 'Recommencer la démarche')]")["href"]).to eq(collectivity_path(collectivity.siret))
      expect(page.text).to include("Code de l'erreur : 422")
    end
  end
end
