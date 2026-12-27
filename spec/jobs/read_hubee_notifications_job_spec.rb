require "rails_helper"

RSpec.describe ReadHubEENotificationsJob, type: :job do
  let(:hubee) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1" }

  def stub_hubee_queue(*names, current_status:, new_status:)
    stub_request(:get, "#{hubee}/notifications")
      .with(query: hash_including("maxResult"))
      .to_return(status: 200, body: names.map { |name| {"id" => "#{name}_notification", "caseId" => "#{name}_case", "eventId" => "#{name}_event", "processCode" => "FormulaireQF"} }.to_json)

    names.each do |name|
      stub_request(:get, "#{hubee}/cases/#{name}_case/events/#{name}_event")
        .to_return(status: 200, body: {"actionType" => "STATUS_UPDATE", "caseCurrentStatus" => current_status, "caseNewStatus" => new_status, "createDateTime" => 1.hour.ago.iso8601(3), "status" => "SENT"}.to_json)
      stub_request(:patch, "#{hubee}/cases/#{name}_case/events/#{name}_event").to_return(status: 204, body: "")
      stub_request(:delete, "#{hubee}/notifications/#{name}_notification").to_return(status: 204, body: "")
    end
  end

  describe "#perform" do
    subject(:job) { described_class.perform_now(items_count: 1) }

    before do
      stub_hubee_token
      stub_hubee_notifications
    end

    it "processes the notifications" do
      expect(ProcessHubEENotification).to receive(:call)
      job
    end

    context "when there are potential remaining notifications" do
      before do
        allow(ProcessHubEENotification).to receive(:call)
      end

      it "enqueues another job" do
        expect { job }.to have_enqueued_job(described_class)
      end
    end

    context "when the page is not full" do
      subject(:job) { described_class.perform_now(items_count: 2) }

      before do
        stub_request(:get, %r{/teledossiers/v1/notifications})
          .to_return(status: 200, body: [{"id" => "our_notification", "caseId" => "our_case", "processCode" => "FormulaireQF"}].to_json)
        stub_request(:delete, %r{/teledossiers/v1/notifications/our_notification}).to_return(status: 204, body: "")
      end

      it "does not read the next page: the queue is empty" do
        expect { job }.not_to have_enqueued_job(described_class)
      end
    end

    context "when the page is not full and holds only another démarche's notifications" do
      subject(:job) { described_class.perform_now(items_count: 2) }

      before do
        stub_request(:get, %r{/teledossiers/v1/notifications})
          .to_return(status: 200, body: [{"id" => "relais_notification", "caseId" => "relais_case", "eventId" => "relais_event", "processCode" => "relais"}].to_json)
      end

      it "stops without reporting the queue as blocked: it is the shared queue's usual state" do
        expect(Sentry).not_to receive(:capture_message)

        expect { job }.not_to have_enqueued_job(described_class)
      end
    end

    context "when the full page holds only another démarche's notifications" do
      before do
        stub_request(:get, %r{/teledossiers/v1/notifications})
          .to_return(status: 200, body: [{"id" => "relais_notification", "caseId" => "relais_case", "eventId" => "relais_event", "processCode" => "relais"}].to_json)
      end

      it "does not read the same page again" do
        expect { job }.not_to have_enqueued_job(described_class)
      end

      it "reports to Sentry that the queue is blocked, with the process codes that block it" do
        expect(Sentry).to receive(:capture_message).with(
          "HubEE: a full page of the notification queue holds none of ours: ours behind it wait until its démarche deletes its own",
          fingerprint: ["hubee-notifications-page-without-ours"],
          extra: {process_codes: {"relais" => 1}}
        )

        job
      end
    end

    context "when the full page holds one of ours among another démarche's notifications" do
      subject(:job) { described_class.perform_now(items_count: 2) }

      before do
        stub_request(:get, %r{/teledossiers/v1/notifications})
          .to_return(status: 200, body: [
            {"id" => "relais_notification", "caseId" => "relais_case", "eventId" => "relais_event", "processCode" => "relais"},
            {"id" => "our_notification", "caseId" => "our_case", "processCode" => "FormulaireQF"},
          ].to_json)
        stub_request(:delete, %r{/teledossiers/v1/notifications/our_notification}).to_return(status: 204, body: "")
      end

      it "reads the next page without reporting the queue as blocked" do
        expect(Sentry).not_to receive(:capture_message)

        expect { job }.to have_enqueued_job(described_class).with(no_args)
      end
    end

    context "when HubEE refuses to delete our notification" do
      before do
        stub_request(:get, %r{/teledossiers/v1/notifications})
          .to_return(status: 200, body: [{"id" => "our_notification", "caseId" => "our_case", "processCode" => "FormulaireQF"}].to_json)
        stub_request(:delete, %r{/teledossiers/v1/notifications/our_notification})
          .to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
      end

      it "fails, so the job is retried" do
        expect { job }.to have_enqueued_job(described_class).with(items_count: 1)
      end

      it "does not read the same page again" do
        expect { job }.not_to have_enqueued_job(described_class).with(no_args)
      end

      context "when HubEE does not answer the delete" do
        before do
          stub_request(:delete, %r{/teledossiers/v1/notifications/our_notification})
            .to_return(status: 503, body: "")
        end

        it "fails, so the job is retried" do
          expect { job }.to have_enqueued_job(described_class).with(items_count: 1)
        end

        it "does not read the same page again" do
          expect { job }.not_to have_enqueued_job(described_class).with(no_args)
        end
      end
    end

    context "when HubEE times out" do
      before do
        stub_request(:get, %r{/teledossiers/v1/notifications}).to_timeout
      end

      it "retries the job" do
        expect { job }.to have_enqueued_job(described_class)
      end
    end
  end

  describe "when HubEE refuses to close the case of one notification" do
    subject(:job) { described_class.perform_now(items_count:) }

    let(:collectivity) { create(:collectivity) }
    let(:items_count) { 2 }

    before do
      stub_hubee_token
      stub_hubee_queue("refused", "accepted", current_status: "SI_RECEIVED", new_status: "DONE")

      %w[refused accepted].each do |name|
        create(:shipment, collectivity:, hubee_case_id: "#{name}_case", hubee_folder_id: "#{name}_folder", hubee_status: :sent)
        stub_request(:patch, "#{hubee}/folders/#{name}_folder").to_return(status: 204, body: "")
      end

      stub_request(:post, "#{hubee}/cases/refused_case/events").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
      stub_request(:post, "#{hubee}/cases/accepted_case/events").to_return(status: 201, body: {"id" => "closed_event"}.to_json)
    end

    it "closes the next notification's shipment and deletes that notification in the same run" do
      job

      expect(Shipment.find_by(hubee_case_id: "accepted_case")).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
      expect(a_request(:delete, "#{hubee}/notifications/accepted_notification")).to have_been_made.once
      expect(a_request(:delete, "#{hubee}/notifications/refused_notification")).not_to have_been_made
    end

    it "sends no error of its own to Sentry: a refused close alerts only once given up" do
      expect(Sentry).not_to receive(:capture_exception)

      job
    end

    it "fails, so the job is retried for the refused close" do
      expect { job }.to have_enqueued_job(described_class).with(items_count: 2)
    end

    it "does not read the next page: the retry reads the queue again from its head" do
      expect { job }.not_to have_enqueued_job(described_class).with(no_args)
    end

    context "when HubEE does not answer the first close" do
      before do
        stub_request(:post, "#{hubee}/cases/refused_case/events").to_timeout
      end

      it "closes the next notification's shipment in the same run" do
        job

        expect(Shipment.find_by(hubee_case_id: "accepted_case")).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
        expect(a_request(:delete, "#{hubee}/notifications/accepted_notification")).to have_been_made.once
      end
    end
  end

  describe "when HubEE fails to give what one notification is about" do
    subject(:job) { described_class.perform_now(items_count: 2) }

    let(:collectivity) { create(:collectivity) }

    before do
      allow(Sentry).to receive(:capture_exception)
      stub_hubee_token
      stub_hubee_queue("failing", "next", current_status: "SENT", new_status: "SI_RECEIVED")
      create(:shipment, collectivity:, hubee_case_id: "next_case", hubee_status: :sent)
    end

    shared_examples "a failure that holds back only its own notification" do
      it "records the next status and keeps only the failing notification in the queue" do
        job

        expect(Shipment.find_by(hubee_case_id: "next_case").hubee_status).to eq("si_received")
        expect(a_request(:delete, "#{hubee}/notifications/next_notification")).to have_been_made.once
        expect(a_request(:delete, "#{hubee}/notifications/failing_notification")).not_to have_been_made
      end

      it "reports the failure to Sentry" do
        job

        expect(Sentry).to have_received(:capture_exception).with(an_instance_of(HubEE::Api::Error)).once
      end

      it "fails, so the job is retried, without reading the next page" do
        expect { job }.to have_enqueued_job(described_class).with(items_count: 2).once

        expect(described_class).not_to have_been_enqueued.with(no_args)
      end
    end

    context "when HubEE does not give the status" do
      before do
        create(:shipment, collectivity:, hubee_case_id: "failing_case", hubee_status: :sent)
        stub_request(:get, "#{hubee}/cases/failing_case/events/failing_event").to_return(status: 503, body: "")
      end

      it_behaves_like "a failure that holds back only its own notification"
    end

    context "when HubEE does not give the case of a status whose shipment the app no longer finds" do
      before do
        stub_request(:get, "#{hubee}/cases/failing_case").to_return(status: 503, body: "")
      end

      it_behaves_like "a failure that holds back only its own notification"
    end
  end
end
