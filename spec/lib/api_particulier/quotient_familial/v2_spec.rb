RSpec.describe ApiParticulier::QuotientFamilial::V2 do
  let(:params) { {access_token: "token", siret: "a_valid_siret"} }

  describe ".get" do
    subject(:quotient_familial) { described_class.get(**params) }
    let(:instance) { instance_double(described_class) }

    before do
      allow(described_class).to receive(:new).and_return(instance)
      allow(instance).to receive(:get).and_return({})
    end

    it "calls the initializer and get methods" do
      expect(described_class).to receive(:new)
      expect(instance).to receive(:get)
      quotient_familial
    end
  end

  describe "#get" do
    subject(:quotient_familial) { described_class.get(**params) }

    let(:expected_response) do
      {
        "allocataires" => [
          {
            "nom_naissance" => "DUBOIS",
            "nom_usage" => "DUBOIS",
            "prenoms" => "ANGELA",
            "date_naissance" => "1962-08-24",
            "sexe" => "F",
          },
        ],
        "enfants" => [],
        "quotient_familial" => {
          "fournisseur" => "CNAF",
          "valeur" => 2550,
          "annee" => 2024,
          "mois" => 2,
          "annee_calcul" => 2024,
          "mois_calcul" => 12,
        },
      }
    end

    before do
      stub_quotient_familial_v2(:cnaf_without_children)
    end

    it "calls the API" do
      expect(quotient_familial).to match(hash_including(expected_response))
    end

    context "when the logger is at debug level" do
      let(:log_output) { StringIO.new }

      before do
        allow(Rails).to receive(:logger).and_return(ActiveSupport::Logger.new(log_output, level: :debug))
      end

      it "logs neither the usager identity nor the quotient familial" do
        quotient_familial

        expect(log_output.string).not_to include("DUBOIS", "ANGELA", "1962-08-24", "2550")
      end
    end

    shared_examples "an unknown parent" do |code|
      it "returns the error without alerting Sentry, as an unknown parent is no failure" do
        expect(Sentry).not_to receive(:capture_message)

        expect(quotient_familial["code"]).to eq(code)
      end
    end

    context "when the MSA does not know the parent" do
      before do
        stub_quotient_familial_v2_with_error(:not_found_msa, status: 404)
      end

      it_behaves_like "an unknown parent", "10003"
    end

    context "when the CNAF does not know the parent" do
      before do
        stub_quotient_familial_v2_with_error(:not_found_cnaf, status: 404)
      end

      it_behaves_like "an unknown parent", "23003"
    end

    context "when no eligible fund knows the parent" do
      before do
        stub_quotient_familial_v2_with_error(:not_found, status: 404)
      end

      it_behaves_like "an unknown parent", "35003"
    end

    context "when the RNCPS does not know the parent" do
      before do
        stub_quotient_familial_v2_with_error(:not_found_rncps, status: 404)
      end

      it_behaves_like "an unknown parent", "40003"
    end

    context "when API Particulier answers 404 for another reason than an unknown parent" do
      before do
        stub_quotient_familial_v2_with_error(:unsupported_api_version, status: 404)
      end

      it "alerts Sentry, as only the unknown parent codes are no failure" do
        expect(Sentry).to receive(:capture_message).with("Version d'API non prise en charge", anything)

        quotient_familial
      end
    end

    {
      "API Particulier does not answer in time" => Net::ReadTimeout,
      "API Particulier refuses the connection" => Errno::ECONNREFUSED,
      "the API Particulier host cannot be resolved" => SocketError,
      "API Particulier closes the connection" => EOFError,
      "the TLS handshake with API Particulier fails" => OpenSSL::SSL::SSLError,
      "API Particulier answers a garbled response" => Net::HTTPBadResponse,
    }.each do |failure, error|
      context "when #{failure}" do
        before do
          stub_quotient_familial_v2_unreachable(error)
        end

        it "returns an unavailable error, so the parent sees the alternatives" do
          expect(quotient_familial).to include(
            "detail" => "Le service qui détient votre quotient familial ne répond pas pour le moment.",
            "report_sent" => true
          )
        end
      end
    end

    context "when the data provider fails" do
      before do
        stub_quotient_familial_v2_with_error(:provider_unknown_error, status: 502)
      end

      it "returns the error" do
        expect(quotient_familial["code"]).to eq("35999")
      end

      it "sends sentry only the request id, siret and error code" do
        expect(Sentry).to receive(:capture_message).with(
          anything,
          extra: {request_id: nil, siret: "a_valid_siret", code: "35999"}
        )

        quotient_familial
      end
    end

    context "when a gateway in front of API Particulier answers an HTML page" do
      before do
        stub_quotient_familial_v2_gateway_error
      end

      it "returns an unavailable error, so the parent sees the alternatives" do
        expect(quotient_familial).to include(
          "detail" => "Le service qui détient votre quotient familial ne répond pas pour le moment.",
          "report_sent" => true
        )
      end

      it "alerts Sentry" do
        expect(Sentry).to receive(:capture_message).with("API Particulier unreachable: JSON::ParserError", anything)

        quotient_familial
      end
    end
  end
end
