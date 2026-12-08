RSpec.describe "Statistics", type: :request do
  around do |example|
    Timecop.freeze(Time.zone.local(2026, 12, 4, 10)) { example.run }
  end

  let(:page) { Capybara.string(response.body) }
  let(:rows) { page.all("tbody tr").map { |row| row.all("th, td").map { |cell| cell.text(normalize_ws: true) } } }
  let!(:collectivity) { create(:collectivity) }

  it "counts today's active collectivités, without test SIRETs nor collectivités no longer in service" do
    Collectivity.find_or_create_by!(siret: "21040107100019") do |majastres|
      majastres.assign_attributes(name: "Majastres", code_cog: "04107", departement: "04", status: "active")
    end
    create(:collectivity, siret: "21130055300016", status: "inactive")
    create(:collectivity, siret: Collectivity::TEST_SIRETS.first)
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))

    get "/stats"

    expect(page).to have_text("2 collectivités en service au 4 décembre 2026", normalize_ws: true)
  end

  it "counts a sending at 00:30 Paris time on the 1st in that month, though UTC still says the month before" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 1, 0, 30))

    get "/stats"

    expect(rows).to eq([["novembre 2026", "1"]])
  end

  it "counts a sending at 23:30 Paris time on the last day of a month in that month" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 10, 31, 23, 30))

    get "/stats"

    expect(rows).to eq([["octobre 2026", "1"]])
  end

  it "leaves out the month in progress, even a sending at 00:30 Paris time on its 1st" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 12, 1, 0, 30))

    get "/stats"

    expect(rows).to eq([["novembre 2026", "1"]])
  end

  it "leaves out sendings to a test SIRET" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))
    create(:shipment, collectivity: create(:collectivity, siret: Collectivity::TEST_SIRETS.first), created_at: Time.zone.local(2026, 11, 10, 12))

    get "/stats"

    expect(rows).to eq([["novembre 2026", "1"]])
  end

  it "counts the sendings of a collectivité no longer in service" do
    create(:shipment, collectivity: create(:collectivity, siret: "21130055300016", status: "inactive"), created_at: Time.zone.local(2026, 11, 20, 12))

    get "/stats"

    expect(rows).to eq([["novembre 2026", "1"]])
  end

  it "lists finished months newest first, sums them and shows the last one in the tiles" do
    create_list(:shipment, 2, collectivity: collectivity, created_at: Time.zone.local(2026, 10, 15, 12))
    create_list(:shipment, 3, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))

    get "/stats"

    expect(page).to have_text("depuis son ouverture en octobre 2026.", normalize_ws: true)
    expect(rows).to eq([["novembre 2026", "3"], ["octobre 2026", "2"]])
    expect(page.find("tfoot td")).to have_text("5")
    expect(page).to have_text("5 quotients familiaux transmis depuis l’ouverture, jusqu’au 30 novembre 2026", normalize_ws: true)
    expect(page).to have_text("3 transmis en novembre 2026 le dernier mois terminé", normalize_ws: true)
  end

  it "keeps counting the sendings of each month after those older than 90 days are deleted" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 8, 20, 12))
    create(:shipment, collectivity: collectivity, hubee_status: :done, created_at: Time.zone.local(2026, 9, 2, 12))
    create(:shipment, collectivity: collectivity, hubee_status: :done, created_at: Time.zone.local(2026, 9, 20, 12))
    create(:shipment, collectivity: create(:collectivity, siret: Collectivity::TEST_SIRETS.first), created_at: Time.zone.local(2026, 9, 3, 12))
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))

    PurgeExpiredShipmentsJob.perform_now
    get "/stats"

    expect(page).to have_text("depuis son ouverture en août 2026.", normalize_ws: true)
    expect(rows).to eq([["novembre 2026", "1"], ["septembre 2026", "2"], ["août 2026", "1"]])
    expect(page.find("tfoot td")).to have_text("4")
  end

  it "writes one collectivité and one quotient familial in the singular" do
    Collectivity.where.not(id: collectivity.id).find_each(&:inactive!)
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))

    get "/stats"

    expect(page).to have_text("1 collectivité en service au 4 décembre 2026", normalize_ws: true)
    expect(page).to have_text("1 quotient familial transmis depuis l’ouverture", normalize_ws: true)
  end

  it "writes the 1st of a month « 1er », and keeps each date on one line" do
    create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 11, 15, 12))

    Timecop.freeze(Time.zone.local(2026, 12, 1, 10)) { get "/stats" }

    expect(page.first(".fr-tile__detail").text).to eq("au 1er\u00A0décembre\u00A02026")
    expect(page.find("tbody th").text).to eq("novembre\u00A02026")
  end

  context "when no month is finished yet" do
    before do
      create(:shipment, collectivity: collectivity, created_at: Time.zone.local(2026, 12, 1, 0, 30))

      get "/stats"
    end

    it "shows the collectivités and the day the first figures come, without a table" do
      expect(page).to have_text("en service au 4 décembre 2026", normalize_ws: true)
      expect(page).to have_css(".fr-alert", text: "Premiers chiffres le 1er janvier 2027", normalize_ws: true)
      expect(page).to have_text("Décembre 2026, le premier mois du service, apparaîtra le 1er janvier 2027.", normalize_ws: true)
      expect(page).to have_no_css("table")
    end
  end
end
