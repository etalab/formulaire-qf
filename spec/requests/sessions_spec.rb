RSpec.describe "FranceConnect login" do
  let(:first_collectivity) { create(:collectivity) }
  let(:second_collectivity) { create(:collectivity, siret: "21750001600019") }

  before do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:france_connect] = OmniAuth::AuthHash.new(
      provider: :france_connect,
      credentials: {token: "token", id_token: "id_token"},
      extra: {raw_info: build(:france_connect_payload)}
    )
    stub_quotient_familial_v2(:msa_with_children)
  end

  after do
    OmniAuth.config.mock_auth.delete(:france_connect)
    OmniAuth.config.test_mode = false
  end

  it "drops the previous parent's quotient familial when the next parent logs in for another collectivité" do
    get collectivity_path(first_collectivity.siret)
    get "/callback"
    get collectivity_path(second_collectivity.siret)
    get "/callback"

    get collectivity_new_shipment_path(first_collectivity.siret)

    expect(response).to redirect_to(collectivity_path(first_collectivity.siret))
  end
end
