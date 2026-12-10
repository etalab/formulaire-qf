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

    def receive_status(shipment, at:, status: "SI_RECEIVED")
      Timecop.freeze(at) { shipment.update_hubee_status!(status) }
    end

    context "with collectivités that have a shipment pending for more than 30 days" do
      let(:silent) { create(:collectivity, name: "CC du Clunisois", siret: "20004105000010") }

      it "names a collectivité that got no status for 30 days, and not one that got a status 10 days ago" do
        silent.update!(last_status_at: Time.zone.local(2026, 11, 7, 12))
        create(:shipment, collectivity: silent, created_at: Time.zone.local(2026, 11, 7, 18))
        create(:shipment, collectivity: silent, created_at: 8.days.ago)
        talking = create(:collectivity, siret: "21350238800019", last_status_at: 10.days.ago)
        create(:shipment, collectivity: talking, created_at: 31.days.ago)
        create(:shipment, collectivity: talking, created_at: 8.days.ago)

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
        create(:shipment, collectivity: silent, created_at: 2.days.from_now)

        Timecop.freeze(Time.zone.local(2027, 1, 8, 8)) { described_class.perform_now }

        expect(alerts.map(&:last)).to eq([
          ["hubee-collectivity-without-status", silent.id.to_s, ""],
          ["hubee-collectivity-without-status", silent.id.to_s, "2026-12-08 08:00:00 +0100"],
        ])
      end

      it "leaves out a collectivité whose old pending shipment was followed only by shipments that got a status, as it answers its files" do
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        receive_status(create(:shipment, collectivity: silent, created_at: 50.days.ago), at: 45.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose old pending shipment is its last one, after shipments that got a status, as no file came to answer since" do
        receive_status(create(:shipment, collectivity: silent, created_at: 70.days.ago), at: 65.days.ago)
        create(:shipment, collectivity: silent, created_at: 60.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose old pending shipment is its last one, even when another collectivité has an older pending shipment" do
        receive_status(create(:shipment, collectivity: silent, created_at: 70.days.ago), at: 65.days.ago)
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        create(:shipment, collectivity: create(:collectivity, siret: "21350238800019", last_status_at: 10.days.ago), created_at: 62.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose old pending shipment is its last one, once the purge deleted the shipments it answered" do
        receive_status(create(:shipment, collectivity: silent, created_at: 100.days.ago), at: 85.days.ago)
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        PurgeExpiredShipmentsJob.perform_now

        job

        expect(alerts).to be_empty
      end

      it "names a collectivité whose last status is older than the 90 days shipments are kept, with one shipment pending for more than 30 days" do
        receive_status(create(:shipment, collectivity: silent, created_at: 120.days.ago), at: 118.days.ago)
        PurgeExpiredShipmentsJob.perform_now
        create(:shipment, collectivity: silent, created_at: 50.days.ago)

        job

        expect(alerts.map(&:first)).to eq(["HubEE: no status from CC du Clunisois (SIRET 20004105000010) for 30 days"])
      end

      it "leaves out a collectivité whose two old pending shipments were both sent before its last status, as it answered what came after" do
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        create(:shipment, collectivity: silent, created_at: 60.days.ago + 2.hours)
        receive_status(create(:shipment, collectivity: silent, created_at: 50.days.ago), at: 45.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose old pending shipment is followed by a pending shipment less than 7 days old, as it had no time to answer it" do
        receive_status(create(:shipment, collectivity: silent, created_at: 70.days.ago), at: 65.days.ago)
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        create(:shipment, collectivity: silent, created_at: 10.hours.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose old pending shipment was sent before its last status, with one unanswered shipment after it, as only shipments after the last status count" do
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        receive_status(create(:shipment, collectivity: silent, created_at: 50.days.ago), at: 45.days.ago)
        create(:shipment, collectivity: silent, created_at: 40.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "leaves out a collectivité whose pending shipments sent after its last status are less than 30 days old, even with an older one sent before it" do
        create(:shipment, collectivity: silent, created_at: 60.days.ago)
        receive_status(create(:shipment, collectivity: silent, created_at: 50.days.ago), at: 45.days.ago)
        create(:shipment, collectivity: silent, created_at: 20.days.ago)
        create(:shipment, collectivity: silent, created_at: 8.days.ago)

        job

        expect(alerts).to be_empty
      end

      it "names a collectivité whose pending shipment sent after its last status, over 30 days old, is followed by another one 7 days old" do
        receive_status(create(:shipment, collectivity: silent, created_at: 70.days.ago), at: 65.days.ago)
        create(:shipment, collectivity: silent, created_at: 40.days.ago)
        create(:shipment, collectivity: silent, created_at: 8.days.ago)

        job

        expect(alerts.map(&:first)).to eq(["HubEE: no status from CC du Clunisois (SIRET 20004105000010) for 30 days"])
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

    context "with a run of shipments still pending 7 days after they were sent" do
      let(:collectivities) { %w[13002526500013 21350238800019 21560171500018].map { |siret| create(:collectivity, siret:) } }
      let(:run_start) { Time.zone.local(2026, 11, 30, 2, 0) }

      def send_shipments(count, from:, collectivities: self.collectivities)
        Array.new(count) do |index|
          create(:shipment, collectivity: collectivities[index % collectivities.size], created_at: from + index.minutes)
        end
      end

      def run_alerts
        alerts.select { |_message, fingerprint| fingerprint.first == "hubee-pending-series" }
      end

      it "gives the start and end times of 10 shipments in a row to 3 collectivités" do
        send_shipments(10, from: run_start)

        job

        expect(run_alerts).to eq([
          ["HubEE: shipments in a row still pending 7 days later, from 30/11/2026 02:00 to 30/11/2026 02:09", ["hubee-pending-series", "2026-11-30 02:00:00 +0100"]],
        ])
      end

      it "gives the run's own start when the shipment sent just before it got a status" do
        receive_status(create(:shipment, collectivity: collectivities.first, created_at: 31.days.ago), at: 30.days.ago)
        send_shipments(10, from: 29.days.ago)

        job

        expect(run_alerts.map(&:last)).to eq([["hubee-pending-series", "2026-11-09 08:00:00 +0100"]])
      end

      it "counts the run across a test collectivité's shipment sent in between" do
        send_shipments(5, from: run_start)
        test_shipment = create(:shipment, collectivity: create(:collectivity, siret: Collectivity::TEST_SIRETS.first), created_at: run_start + 5.minutes + 30.seconds)
        receive_status(test_shipment, at: run_start + 1.day)
        send_shipments(5, from: run_start + 6.minutes)

        job

        expect(run_alerts.size).to eq(1)
      end

      it "leaves out 9 shipments in a row" do
        send_shipments(9, from: run_start)

        job

        expect(run_alerts).to be_empty
      end

      it "leaves out 10 shipments in a row to 2 collectivités" do
        send_shipments(10, from: run_start, collectivities: collectivities.first(2))

        job

        expect(run_alerts).to be_empty
      end

      it "leaves out 10 shipments when one in the middle got its first status 2 days after it was sent, even with its last status on day 8" do
        shipments = send_shipments(10, from: run_start)
        receive_status(shipments[5], at: run_start + 2.days)
        receive_status(shipments[5], at: run_start + 8.days, status: "DONE")

        job

        expect(run_alerts).to be_empty
      end

      it "counts a shipment whose first status came 8 days after it was sent as still pending 7 days later" do
        shipments = send_shipments(10, from: run_start)
        receive_status(shipments[5], at: run_start + 8.days)

        job

        expect(run_alerts.size).to eq(1)
      end

      it "keeps a reported run as one Sentry issue when late statuses arrive on its shipments" do
        shipments = send_shipments(40, from: run_start)
        job
        receive_status(shipments[13], at: run_start + 9.days)
        receive_status(shipments[27], at: run_start + 9.days)

        Timecop.freeze(run_start + 10.days) { described_class.perform_now }

        expect(run_alerts.map(&:last)).to eq([["hubee-pending-series", "2026-11-30 02:00:00 +0100"]] * 2)
      end

      it "leaves out shipments sent less than 7 days ago" do
        send_shipments(10, from: 7.days.ago + 1.minute)

        job

        expect(run_alerts).to be_empty
      end

      it "reports a run as one Sentry issue, every day until its start is 30 days old" do
        send_shipments(10, from: run_start)

        [run_start + 29.days, run_start + 31.days].each do |day|
          Timecop.freeze(day) { described_class.perform_now }
        end
        job

        expect(run_alerts.map(&:last)).to eq([["hubee-pending-series", "2026-11-30 02:00:00 +0100"]] * 2)
      end

      it "leaves out a run that started more than 30 days ago, even with its later shipments inside the 30 days" do
        send_shipments(12, from: 30.days.ago - 2.minutes)

        job

        expect(run_alerts).to be_empty
      end
    end
  end
end
