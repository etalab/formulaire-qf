require "rails_helper"

RSpec.describe AlertPendingShipmentsJob, type: :job do
  describe "#perform" do
    subject(:job) { described_class.perform_now }

    around do |example|
      Timecop.freeze(Time.zone.local(2026, 12, 8, 8)) { example.run }
    end

    let(:alerts) { [] }

    before do
      allow(Sentry).to receive(:capture_message) { |message, fingerprint:| alerts << [message, fingerprint] }
    end

    context "with collectivités that have a shipment pending for more than 30 days" do
      let(:silent) { create(:collectivity, name: "CC du Clunisois", siret: "20004105000010") }

      it "names a collectivité that got no status for 30 days, and not one that got a status 10 days ago" do
        silent.update!(last_status_at: Time.zone.local(2026, 11, 7, 12))
        create(:shipment, collectivity: silent, created_at: 31.days.ago)
        talking = create(:collectivity, siret: "21350238800019", last_status_at: 10.days.ago)
        create(:shipment, collectivity: talking, created_at: 31.days.ago)

        job

        expect(alerts).to eq([
          ["HubEE: no status from CC du Clunisois (SIRET 20004105000010) for 30 days", ["hubee-collectivity-without-status", silent.id.to_s, "2026-11-07 12:00:00 +0100"]],
        ])
      end

      it "names a collectivité that never got a status" do
        create(:shipment, collectivity: silent, created_at: 31.days.ago)

        job

        expect(alerts).to eq([
          ["HubEE: no status from CC du Clunisois (SIRET 20004105000010) for 30 days", ["hubee-collectivity-without-status", silent.id.to_s, ""]],
        ])
      end

      it "names a reported collectivité again, as a new Sentry issue, once it got a status and then stopped for 30 days again" do
        create(:shipment, collectivity: silent, created_at: 31.days.ago)
        job
        answered = create(:shipment, collectivity: silent)
        answered.update_hubee_status!("SI_RECEIVED")
        create(:shipment, collectivity: silent, created_at: 1.minute.from_now)

        Timecop.freeze(Time.zone.local(2027, 1, 8, 8)) { described_class.perform_now }

        expect(alerts.map(&:last)).to eq([
          ["hubee-collectivity-without-status", silent.id.to_s, ""],
          ["hubee-collectivity-without-status", silent.id.to_s, "2026-12-08 08:00:00 +0100"],
        ])
      end

      it "leaves out an inactive collectivité and a test collectivité, as nothing can be relaunched there" do
        create(:shipment, collectivity: create(:collectivity, siret: "21560171500018", status: "inactive"), created_at: 31.days.ago)
        create(:shipment, collectivity: create(:collectivity, siret: Collectivity::TEST_SIRETS.first), created_at: 31.days.ago)
        create(:shipment, collectivity: silent, created_at: 31.days.ago)

        job

        expect(alerts.map(&:first)).to eq(["HubEE: no status from CC du Clunisois (SIRET 20004105000010) for 30 days"])
      end
    end

    it "leaves out a collectivité silent for 30 days whose pending shipments are less than 30 days old, and one with no pending shipment" do
      create(:shipment, collectivity: create(:collectivity), created_at: 29.days.ago)
      quiet = create(:collectivity, siret: "21350238800019", last_status_at: 40.days.ago)
      create(:shipment, collectivity: quiet, hubee_status: :done, created_at: 45.days.ago)

      job

      expect(alerts).to be_empty
    end
  end
end
