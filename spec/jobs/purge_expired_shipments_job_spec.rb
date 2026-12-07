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
  end
end
