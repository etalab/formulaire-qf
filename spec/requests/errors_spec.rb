RSpec.describe "Authentication errors", type: :request do
  describe "GET /auth/failure" do
    let(:collectivity) { create(:collectivity, name: "Majastres") }

    def page
      response.parsed_body
    end

    it "keeps a known FranceConnect failure code in its own Sentry group, as today" do
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure access_denied",
        extra: {message: "access_denied"},
        tags: {failure_message: "access_denied"}
      )

      get "/auth/failure", params: {message: "access_denied", strategy: "france_connect", nom: "DUBOIS"}
    end

    it "puts two different invented texts in one common Sentry group, each with the text it received" do
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure unknown",
        extra: {message: "invalid_credentials"},
        tags: {failure_message: "invalid_credentials"}
      )
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure unknown",
        extra: {message: "Appelez le 01 23 45 67 89"},
        tags: {failure_message: "Appelez le 01 23 45 67 89"}
      )

      get "/auth/failure", params: {message: "invalid_credentials", strategy: "france_connect", nom: "DUBOIS"}
      get "/auth/failure", params: {message: "Appelez le 01 23 45 67 89", strategy: "france_connect"}
    end

    it "cuts the text received to 200 characters, the longest tag Sentry keeps" do
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure unknown",
        extra: {message: "a" * 300},
        tags: {failure_message: "a" * 200}
      )

      get "/auth/failure", params: {message: "a" * 300}
    end

    it "takes a list put in the address as an unknown text, not a crash" do
      expect(Sentry).to receive(:capture_message).with(
        "Authentication failure unknown",
        extra: {message: ["access_denied"]},
        tags: {failure_message: '["access_denied"]'}
      )

      get "/auth/failure", params: {message: ["access_denied"]}

      expect(response).to have_http_status(:ok)
    end

    it "tells a parent who cancelled on FranceConnect that nothing was sent, and lets them retry for their collectivité" do
      get collectivity_path(collectivity.siret)

      get "/auth/failure", params: {message: "access_denied", strategy: "france_connect"}

      expect(page.at("h1").text).to eq("La connexion avec FranceConnect n'a pas abouti")
      expect(page.at("title").text).to eq("La connexion avec FranceConnect n'a pas abouti | Quotient-familial.numerique.gouv.fr")
      expect(page.text).to include("Nous n'avons rien transmis à Majastres.")
      expect(page.text).to include("Vous avez peut-être annulé la connexion sur FranceConnect, ou FranceConnect n'a pas pu confirmer votre identité.")
      expect(page.at_xpath("//a[contains(., 'Réessayer avec FranceConnect')]")["href"]).to eq(collectivity_path(collectivity.siret))
      expect(page.at_xpath(%(//a[contains(., "Je n'utilise pas FranceConnect")]))["href"]).to eq(no_france_connect_collectivity_path(collectivity.siret))
      expect(page.text).not_to include("access_denied")
    end

    it "tells a parent whose cookies were lost to allow them, and sends them back to the collectivités search" do
      get "/auth/failure", params: {message: "csrf_detected", strategy: "france_connect"}

      expect(page.text).to include("Nous n'avons rien transmis à votre collectivité.")
      expect(page.text).to include("Ce site a besoin des cookies de votre navigateur pour vous connecter. Ils ont peut-être été effacés, ou bloqués par une extension, pendant la connexion. Autorisez les cookies de www.example.com, puis recommencez la démarche.")
      expect(page.css("main a.fr-btn").map { |link| [link.text.strip, link["href"]] }).to eq([["Recommencer la démarche", collectivities_path]])
    end

    it "never shows the text put in the address, only a message of the service" do
      get collectivity_path(collectivity.siret)

      get "/auth/failure", params: {message: "Appelez le 01 23 45 67 89", strategy: "france_connect"}

      expect(page.text).to include("Un problème technique a interrompu la connexion. Réessayez dans quelques minutes.")
      expect(page.text).not_to include("Appelez")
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

    it "shows a badly encoded collectivité address as a broken link, with its own code" do
      get "/collectivites/%FF"

      expect(response).to have_http_status(:bad_request)
      expect(page.at("h1").text).to eq("Ce lien ne fonctionne plus")
      expect(page.text).to include("Code de l'erreur : 400")
    end
  end

  describe "a request that is not for a page" do
    it "answers an error under /api with Rails' JSON error body" do
      get "/api/une-route-qui-n-existe-pas"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("status" => 404, "error" => "Not Found")
    end

    it "answers a request that asks for JSON with Rails' JSON error body" do
      get "/une-page-qui-n-existe-pas", headers: {"Accept" => "application/json"}

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("status" => 404, "error" => "Not Found")
    end
  end

  describe "a request that asks for neither HTML nor JSON" do
    it "shows the broken link page to a tool that accepts any format, as curl and link checkers do" do
      get "/une-page-qui-n-existe-pas", headers: {"Accept" => "*/*"}

      expect(response).to have_http_status(:not_found)
      expect(page.at("h1").text).to eq("Ce lien ne fonctionne plus")
    end

    it "shows the broken link page to a request for plain text" do
      get "/une-page-qui-n-existe-pas", headers: {"Accept" => "text/plain"}

      expect(response).to have_http_status(:not_found)
      expect(page.at("h1").text).to eq("Ce lien ne fonctionne plus")
    end
  end

  describe "a request whose parameters cannot be read" do
    it "answers a link with a badly encoded address with its 400, not a crash" do
      get "/faq?q=%"

      expect(response).to have_http_status(:bad_request)
    end

    it "answers an unreadable JSON body with its 400, not a crash" do
      post collectivity_shipments_path(collectivity.siret), params: "{", headers: {"Content-Type" => "application/json"}

      expect(response).to have_http_status(:bad_request)
    end

    it "answers an unknown address with a badly encoded query with its 404, not a crash" do
      get "/une-page-qui-n-existe-pas?q=%"

      expect(response).to have_http_status(:not_found)
    end

    it "answers an unknown address with an unreadable JSON body with its 404, not a crash" do
      post "/une-page-qui-n-existe-pas", params: "{", headers: {"Content-Type" => "application/json"}

      expect(response).to have_http_status(:not_found)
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

  describe "a crash of the service" do
    before do
      OmniAuth.config.test_mode = true
      OmniAuth.config.mock_auth[:france_connect] = OmniAuth::AuthHash.new(
        provider: :france_connect,
        credentials: {token: "token", id_token: "id_token"},
        extra: {raw_info: build(:france_connect_payload)}
      )
      stub_request(:get, %r{particulier.api.gouv.fr/v3/dss/quotient_familial}).to_raise(RuntimeError)
    end

    after do
      OmniAuth.config.mock_auth.delete(:france_connect)
      OmniAuth.config.test_mode = false
    end

    it "tells the parent the problem is ours and that nothing was sent without a confirmation page" do
      get collectivity_path(collectivity.siret)

      get "/callback"

      expect(response).to have_http_status(:internal_server_error)
      expect(page.at("h1").text).to eq("Le service ne répond pas pour le moment")
      expect(page.text).to include("Le problème vient de notre service, pas de vous. Notre équipe technique a été prévenue.")
      expect(page.text).to include("Si vous n'avez pas vu la page de confirmation, votre quotient familial n'a pas été transmis à Majastres.")
      expect(page.at_xpath("//a[contains(., 'Réessayer')]")["href"]).to eq(collectivity_path(collectivity.siret))
      expect(page.text).to include("Code de l'erreur : 500")
    end
  end

  describe "a FranceConnect failure that OmniAuth turns into a failure code" do
    it "reports an exception OmniAuth caught on its own, so a new kind of outage opens its own Sentry issue" do
      stub_request(:get, "https://#{Settings.france_connect.host}/api/v2/.well-known/openid-configuration").to_return(status: 503)

      expect(Sentry).to receive(:capture_exception).with(an_instance_of(OpenIDConnect::Discovery::DiscoveryFailed))

      post "/auth/france_connect"

      expect(response).to redirect_to(%r{\A/auth/failure\?message=})
    end

    it "does not report the exception when FranceConnect sends a failure code back" do
      expect(Sentry).not_to receive(:capture_exception)

      get "/callback", params: {error: "access_denied"}

      expect(response).to redirect_to("/auth/failure?message=access_denied&strategy=france_connect")
    end

    describe "when FranceConnect answers the code exchange with an error" do
      let(:france_connect) { "https://#{Settings.france_connect.host}/api/v2" }

      before do
        stub_request(:get, "#{france_connect}/.well-known/openid-configuration").to_return(
          status: 200,
          headers: {"Content-Type" => "application/json"},
          body: {
            issuer: france_connect,
            authorization_endpoint: "#{france_connect}/authorize",
            token_endpoint: "#{france_connect}/token",
            userinfo_endpoint: "#{france_connect}/userinfo",
            jwks_uri: "#{france_connect}/jwks",
            response_types_supported: ["code"],
            subject_types_supported: ["public"],
            id_token_signing_alg_values_supported: ["ES256"],
          }.to_json
        )
      end

      def come_back_from_france_connect
        post "/auth/france_connect"
        state = Rack::Utils.parse_query(URI(response.location).query)["state"]

        get "/callback", params: {code: "code", state:}
      end

      it "reports a 5xx of FranceConnect on its own, so an outage of the code exchange opens its own Sentry issue beside the failure page event" do
        stub_request(:post, "#{france_connect}/token").to_return(status: 502, body: "<html>Bad Gateway</html>", headers: {"Content-Type" => "text/html"})

        expect(Sentry).to receive(:capture_exception).with(an_object_having_attributes(class: Rack::OAuth2::Client::Error, status: 502))

        come_back_from_france_connect

        expect(response).to redirect_to("/auth/failure?message=Unknown&strategy=france_connect")
      end

      it "leaves a refused code to the common failure group, with no exception" do
        stub_request(:post, "#{france_connect}/token").to_return(status: 400, body: {error: "invalid_grant"}.to_json, headers: {"Content-Type" => "application/json"})

        expect(Sentry).not_to receive(:capture_exception)

        come_back_from_france_connect

        expect(response).to redirect_to("/auth/failure?message=invalid_grant&strategy=france_connect")
      end
    end
  end
end
