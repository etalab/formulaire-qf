RSpec.describe HubEE::Api, type: :api do
  describe ".session" do
    subject(:session) { described_class.session }

    it { is_expected.to be_a(described_class) }
  end

  describe "when HubEE does not answer" do
    subject(:create_folder) { described_class.session.create_folder(folder: build(:hubee_folder)) }

    context "when the token endpoint answers a 502 HTML page" do
      before do
        stub_hubee_token_with_error
      end

      it { expect { create_folder }.to raise_error(HubEE::Api::Error) }
    end

    context "when the token endpoint times out" do
      before do
        stub_request(:post, Settings.hubee.token_url).to_timeout
      end

      it "raises a HubEE error caused by the timeout" do
        expect { create_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error.cause).to be_a(Net::OpenTimeout) }
      end
    end

    context "when HubEE accepts the connection and never answers" do
      let(:silent_hubee) { TCPServer.new("127.0.0.1", 0) }

      before do
        allow(Settings.hubee).to receive(:token_url).and_return("https://127.0.0.1:#{silent_hubee.addr[1]}/oauth2/token")
      end

      after { silent_hubee.close }

      it "gives up in less than the 30 seconds a parent may wait for the failure page" do
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        expect { create_folder }.to raise_error(HubEE::Api::Error)
        expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 30
      end
    end

    context "when the token endpoint refuses the connection" do
      before do
        stub_request(:post, Settings.hubee.token_url).to_raise(Errno::ECONNREFUSED)
      end

      it "raises a HubEE error caused by the refused connection" do
        expect { create_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error.cause).to be_a(Errno::ECONNREFUSED) }
      end
    end

    context "when the folder call times out" do
      before do
        stub_hubee_token
        stub_request(:post, "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders").to_raise(Net::ReadTimeout)
      end

      it "raises a HubEE error caused by the timeout" do
        expect { create_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error.cause).to be_a(Net::ReadTimeout) }
      end
    end

    context "when HubEE closes the connection in the middle of the folder call" do
      before do
        stub_hubee_token
        stub_request(:post, "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders").to_raise(EOFError)
      end

      it "raises a HubEE error caused by the closed connection" do
        expect { create_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error.cause).to be_a(EOFError) }
      end
    end

    context "when HubEE answers the folder call with a garbled response" do
      before do
        stub_hubee_token
        stub_request(:post, "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders").to_raise(Net::HTTPBadResponse)
      end

      it "raises a HubEE error caused by the garbled response" do
        expect { create_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error.cause).to be_a(Net::HTTPBadResponse) }
      end
    end
  end

  describe "API" do
    let(:access_token) { "access_token_123" }
    let(:session) { described_class.session }

    before do
      stub_hubee_token
      allow(SecureRandom).to receive(:hex).and_return("abcdef1234567thiswontbeused")
    end

    describe "#active_subscriptions" do
      subject(:response) { session.active_subscriptions }

      before do
        stub_hubee_active_subscriptions
      end

      let(:expected_body) do
        array_including(
          a_hash_including(
            "subscriber" => a_hash_including(
              "name" => "COMMUNE DE MAJASTRES",
              "companyRegister" => "21040107100019",
              "branchCode" => "04107"
            )
          )
        )
      end

      it { is_expected.to be_a_success }

      it "returns the active subscriptions" do
        expect(response.body).to match(expected_body)
      end
    end

    describe "#close_case" do
      subject(:close_case) { session.close_case(case_id:, current_status: "IN_PROGRESS") }

      let(:case_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }
      let(:case_url) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/cases/#{case_id}" }

      before do
        stub_hubee_create_event
      end

      it "records the move to CLOSED on the case without notifying the collectivity" do
        close_case

        expect(
          a_request(:post, "#{case_url}/events")
            .with(body: hash_including("caseCurrentStatus" => "IN_PROGRESS", "caseNewStatus" => "CLOSED", "notification" => false))
        ).to have_been_made.once
      end

      context "when HubEE refuses the CLOSED event" do
        before do
          stub_request(:post, "#{case_url}/events").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
        end

        it "fails with HubEE's code, so the close is retried while the case is still open in HubEE" do
          expect { close_case }.to raise_error(HubEE::Api::Refused) { |refusal| expect(refusal.code).to eq(400) }
        end
      end

      shared_examples "a close HubEE did not answer" do
        it "fails as when HubEE does not answer, as the answer says nothing about the case" do
          expect { close_case }.to raise_error(HubEE::Api::Error) { |error| expect(error).not_to be_a(HubEE::Api::Refused) }
        end
      end

      context "when HubEE answers the CLOSED event with a 502" do
        before do
          stub_request(:post, "#{case_url}/events").to_return(status: 502, body: "<html>Bad Gateway</html>")
        end

        it_behaves_like "a close HubEE did not answer"
      end

      context "when HubEE answers the CLOSED event with a 503" do
        before do
          stub_request(:post, "#{case_url}/events").to_return(status: 503, body: "<html>Service Unavailable</html>")
        end

        it_behaves_like "a close HubEE did not answer"
      end

      context "when HubEE answers the CLOSED event with a 429" do
        before do
          stub_request(:post, "#{case_url}/events").to_return(status: 429, body: {"errors" => ["too many requests"]}.to_json)
        end

        it_behaves_like "a close HubEE did not answer"
      end
    end

    describe "#close_folder" do
      subject(:close_folder) { session.close_folder(folder_id: "3fa85f64-5717-4562-b3fc-2c963f66afa6") }

      let(:folder_url) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders/3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      before do
        stub_hubee_close_folder
      end

      it "closes the folder" do
        close_folder

        expect(a_request(:patch, folder_url).with(body: {"globalStatus" => "CLOSED"})).to have_been_made.once
      end

      context "when HubEE refuses to close the folder" do
        before do
          stub_request(:patch, folder_url).to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
        end

        it "fails with HubEE's code, so the close is retried while the folder is still open in HubEE" do
          expect { close_folder }.to raise_error(HubEE::Api::Refused) { |refusal| expect(refusal.code).to eq(400) }
        end
      end

      context "when HubEE answers the folder close with a 503" do
        before do
          stub_request(:patch, folder_url).to_return(status: 503, body: "<html>Service Unavailable</html>")
        end

        it "fails as when HubEE does not answer, as the answer says nothing about the folder" do
          expect { close_folder }.to raise_error(HubEE::Api::Error) { |error| expect(error).not_to be_a(HubEE::Api::Refused) }
        end
      end
    end

    describe "#create_folder" do
      subject(:response) { session.create_folder(folder: folder) }

      let(:attachments) { [json_attachment, xml_attachment, pdf_attachment] }
      let(:cases) { [build(:hubee_case)] }
      let(:folder) { build(:hubee_folder, attachments: attachments, cases: cases) }
      let(:json_attachment) { build(:hubee_attachment, :with_file) }
      let(:pdf_attachment) { build(:hubee_attachment, :with_file, file_name: "quotient_familial_Heinemeier_Hansson_David.pdf", mime_type: "application/pdf", file_size: 3079) }
      let(:xml_attachment) { build(:hubee_attachment, :with_file, file_name: "FormulaireQF.xml", mime_type: "application/xml", file_size: 1543) }

      context "when the folder is succesfully created" do
        let(:expected_body) do
          a_hash_including(
            "id" => "3fa85f64-5717-4562-b3fc-2c963f66afa6",
            "attachments" => array_including(
              a_hash_including(
                "id" => "a66abb0c-52d1-4e50-9195-22526fb7ce92"
              ),
              a_hash_including(
                "id" => "a66abb0c-52d1-4e50-9195-22526fb7ce93"
              ),
              a_hash_including(
                "id" => "a66abb0c-52d1-4e50-9195-22526fb7ce94"
              )
            )
          )
        end

        before do
          stub_hubee_create_folder
        end

        it { is_expected.to be_a_success }

        it "returns the created the folder" do
          expect(response.body).to match(expected_body)
        end
      end

      context "when hubee returns an error" do
        before do
          stub_hubee_create_folder_with_error
        end

        it { is_expected.not_to be_a_success }

        it "sends a message to sentry" do
          expect(Sentry).to receive(:capture_message).with(
            "Hubee Error 500 on POST /teledossiers/v1/folders",
            anything
          )
          response
        end
      end

      context "when hubee rejects the folder" do
        before do
          stub_request(:post, "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders")
            .to_return(status: 422, body: {applicant: folder.applicant}.to_json, headers: {"X-Request-Id" => "request-123"})
        end

        it "sends sentry only the request id" do
          expect(Sentry).to receive(:capture_message).with(
            "Hubee Error 422 on POST /teledossiers/v1/folders",
            extra: {request_id: "request-123"}
          )

          response
        end
      end
    end

    describe "#delete_folder" do
      subject(:response) { session.delete_folder(folder_id: folder_id) }

      let(:folder_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the folder is succesfully deleted" do
        before do
          stub_hubee_delete_folder
        end

        it { is_expected.to be_a_success }

        it "deletes the folder" do
          expect(response.code).to eq(204)
        end
      end
    end

    describe "#delete_notification" do
      subject(:response) { session.delete_notification(notification_id: notification_id) }

      let(:notification_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the notification is succesfully deleted" do
        before do
          stub_hubee_delete_notification
        end

        it { is_expected.to be_a_success }

        it "deletes the notification" do
          expect(response.code).to eq(204)
        end
      end
    end

    describe "#event" do
      subject(:response) { session.event(id:, case_id:) }

      let(:id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }
      let(:case_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the event is succesfully retrieved" do
        before do
          stub_hubee_event
        end

        it { is_expected.to be_a_success }

        it "retrieves the event" do
          expect(response.body).to include("id" => "905055ea-ed37-4556-9db6-97ba89fcb91f")
        end
      end
    end

    describe "#mark_folder_complete" do
      subject(:response) { session.mark_folder_complete(folder_id: folder_id) }

      let(:folder_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the folder is succesfully marked as complete" do
        before do
          stub_hubee_mark_folder_complete
        end

        it { is_expected.to be_a_success }

        it "marks the folder as complete" do
          expect(response.code).to eq(204)
        end
      end
    end

    describe "#notifications" do
      subject(:response) { session.notifications }

      before do
        stub_hubee_notifications
      end

      let(:expected_response) do
        array_including(
          a_hash_including(
            "caseId" => "3fa85f64-5717-4562-b3fc-2c963f66afa",
            "eventId" => "3fa85f64-5717-4562-b3fc-2c963f66afa",
            "processCode" => "FormulaireQF",
            "id" => "3fa85f64-5717-4562-b3fc-2c963f66afa"
          )
        )
      end

      it { is_expected.to be_a_success }

      it "returns the notifications" do
        expect(response.body).to match(expected_response)
      end
    end

    describe "#update_event" do
      subject(:response) { session.update_event(id:, case_id:) }

      let(:id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }
      let(:case_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the event is succesfully updated" do
        before do
          stub_hubee_update_event
        end

        it { is_expected.to be_a_success }

        it "updates the event" do
          expect(response.code).to eq(204)
        end
      end
    end

    describe "#upload_attachment" do
      subject(:response) { session.upload_attachment(attachment: attachment, folder_id: folder_id) }

      let(:attachment) { build(:hubee_attachment, :with_file, id: "a66abb0c-52d1-4e50-9195-22526fb7ce92") }
      let(:folder_id) { "3fa85f64-5717-4562-b3fc-2c963f66afa6" }

      context "when the attachment is succesfully uploaded" do
        before do
          stub_hubee_upload_attachment
        end

        it { is_expected.to be_a_success }

        it "uploads the attachment" do
          expect(response.code).to eq(204)
        end
      end
    end
  end
end
