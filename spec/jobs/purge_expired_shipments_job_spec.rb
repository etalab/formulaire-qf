require "rails_helper"

RSpec.describe PurgeExpiredShipmentsJob, type: :job do
  describe "#perform" do
    subject(:job) { described_class.perform_now }

    it "removes the HubEE ids of a shipment sent more than 30 days ago, with no final status yet" do
      shipment = create(:shipment, hubee_status: :in_progress, created_at: 31.days.ago)

      job

      expect(shipment.reload).to have_attributes(hubee_case_id: nil, hubee_folder_id: nil)
    end

    it "removes the case id kept after the final status of a shipment sent more than 30 days ago" do
      shipment = create(:shipment, hubee_status: :done, hubee_folder_id: nil, created_at: 31.days.ago)

      job

      expect(shipment.reload.hubee_case_id).to be_nil
    end

    it "keeps the HubEE ids of a shipment sent less than 30 days ago" do
      shipment = create(:shipment, hubee_status: :in_progress, created_at: 29.days.ago)

      job

      expect(shipment.reload).to have_attributes(hubee_case_id: "case_uuid", hubee_folder_id: "folder_uuid")
    end

    context "with shipments sent more than 90 days ago" do
      around do |example|
        Timecop.freeze(Time.zone.local(2026, 12, 7, 12)) { example.run }
      end

      let(:collectivity) { create(:collectivity) }
      let(:test_collectivity) { create(:collectivity, siret: Collectivity::TEST_SIRETS.first) }

      def counts
        MonthlyShipmentCount.order(:collectivity_id, :month, :hubee_status).map { |count| [count.collectivity_id, count.month, count.hubee_status, count.total] }
      end

      it "deletes them and keeps one count per collectivité, Paris month and status, test SIRETs included" do
        create_list(:shipment, 2, collectivity:, hubee_status: :done, created_at: Time.zone.local(2026, 8, 20, 12))
        create(:shipment, collectivity:, hubee_status: :refused, created_at: Time.zone.local(2026, 8, 21, 12))
        create(:shipment, collectivity:, hubee_status: :done, created_at: Time.zone.local(2026, 9, 1, 0, 30))
        create(:shipment, collectivity: test_collectivity, hubee_status: :in_progress, created_at: Time.zone.local(2026, 9, 2, 12))

        job

        expect(Shipment.count).to eq(0)
        expect(counts).to eq([
          [collectivity.id, Date.new(2026, 8, 1), "done", 2],
          [collectivity.id, Date.new(2026, 8, 1), "refused", 1],
          [collectivity.id, Date.new(2026, 9, 1), "done", 1],
          [test_collectivity.id, Date.new(2026, 9, 1), "in_progress", 1],
        ])
      end

      it "adds them to the count of shipments of the same month deleted on an earlier day" do
        MonthlyShipmentCount.create!(collectivity:, month: Date.new(2026, 9, 1), hubee_status: "done", total: 2)
        create(:shipment, collectivity:, hubee_status: :done, created_at: Time.zone.local(2026, 9, 8, 11))

        job

        expect(counts).to eq([[collectivity.id, Date.new(2026, 9, 1), "done", 3]])
      end

      it "keeps a shipment sent less than 90 days ago, out of the count" do
        shipment = create(:shipment, collectivity:, hubee_status: :done, created_at: Time.zone.local(2026, 9, 8, 13))

        job

        expect(Shipment.exists?(shipment.id)).to be(true)
        expect(counts).to be_empty
      end
    end

    context "when a second purge starts before the first one commits" do
      self.use_transactional_tests = false

      after do
        MonthlyShipmentCount.delete_all
        Shipment.delete_all
        Collectivity.destroy_all
      end

      def purge_in_thread(backend_pids)
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do |connection|
            backend_pids << connection.select_value("SELECT pg_backend_pid()")
            described_class.perform_now
          end
        end
      end

      def wait_until_both_purges_wait_on_a_lock(backend_pids)
        pids = Array.new(2) { backend_pids.pop(timeout: 5) }.join(", ")
        Timeout.timeout(5) do
          sleep 0.01 until ActiveRecord::Base.uncached { ActiveRecord::Base.connection.select_value("SELECT count(*) FROM pg_locks WHERE NOT granted AND pid IN (#{pids})") } == 2
        end
      end

      it "counts each deleted shipment once" do
        shipment = create(:shipment, hubee_status: :done, hubee_case_id: nil, hubee_folder_id: nil, created_at: 91.days.ago)

        purges = Shipment.transaction do
          Shipment.lock.find(shipment.id)
          backend_pids = Queue.new
          [purge_in_thread(backend_pids), purge_in_thread(backend_pids)].tap { wait_until_both_purges_wait_on_a_lock(backend_pids) }
        end
        purges.each(&:join)

        expect(MonthlyShipmentCount.sum(:total)).to eq(1)
      end
    end
  end
end
