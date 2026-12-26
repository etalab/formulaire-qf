require "rails_helper"

RSpec.describe ProcessHubEENotification, type: :interactor do
  subject(:interactor) { described_class.call(notification: notification_hash) }

  let(:action_type) { "STATUS_UPDATE" }
  let(:event_id) { "5678" }
  let(:event_status) { "SENT" }
  let(:notification_hash) do
    {
      "caseId" => "1234",
      "eventId" => event_id,
      "processCode" => process_code,
      "id" => "abcd",
    }
  end
  let(:process_code) { "FormulaireQF" }

  describe ".call" do
    let(:event_payload) do
      {
        "actionType" => action_type,
        "attachments" => [],
        "author" => "John Doe",
        "caseCurrentStatus" => "SENT",
        "caseNewStatus" => status,
        "comment" => "",
        "createDateTime" => "2024-07-04T08:54:15.438+00:00",
        "id" => "905055ea-ed37-4556-9db6-97ba89fcb91f",
        "message" => "",
        "notification" => true,
        "partnerAttributes" => nil,
        "partnerInfo" => {
          "editorName" => "SOMEEDITOR",
          "applicationName" => "Portail",
          "softwareVersion" => "2.2.2",
        },
        "status" => event_status,
        "transmitter" => {
          "type" => "SI",
          "branchCode" => "04107",
          "companyRegister" => "21040107100019",
        },
        "updateDateTime" => nil,
      }
    end
    let(:session) { instance_double(HubEE::Api) }
    let(:status) { "SI_RECEIVED" }

    before do
      allow(HubEE::Api).to receive(:session).and_return(session)
      allow(session).to receive(:event).and_return(event_payload)
      allow(session).to receive(:update_event)
      allow(session).to receive(:delete_notification)
    end

    shared_examples "an ignored notification" do
      it "deletes the notification" do
        expect(session).to receive(:delete_notification)
        interactor
      end

      it "does not update the event" do
        expect(session).not_to receive(:update_event)
        interactor
      end
    end

    context "when the notification is for FormulaireQF" do
      context "when the notification is for an existing folder" do
        context "when the event is fetch correctly" do
          context "when the event is sent" do
            context "when the event is a status update" do
              let!(:shipment) { create(:shipment, hubee_case_id: case_id) }

              let(:case_id) { "1234" }

              it "update the hubee event" do
                expect(session).to receive(:update_event)
                interactor
              end

              context "when the event is processable" do
                it "deletes the notification" do
                  expect(session).to receive(:delete_notification)
                  interactor
                end

                context "when there is a matching shipment" do
                  it "updates the shipment status" do
                    expect { interactor }.to change { shipment.reload.hubee_status }.to("si_received")
                  end

                  context "when the event is a final status" do
                    let(:status) { "DONE" }

                    before do
                      allow(session).to receive(:close_case)
                      allow(session).to receive(:close_folder)
                    end

                    it "erases the folder id and keeps the case id" do
                      expect {
                        interactor
                        shipment.reload
                      }.to change { shipment.hubee_folder_id }.to(nil)
                        .and not_change { shipment.hubee_case_id }
                    end

                    it "closes the case and its folder" do
                      interactor

                      expect(session).to have_received(:close_case).with(case_id: "1234", current_status: "SENT")
                      expect(session).to have_received(:close_folder).with(folder_id: "folder_uuid")
                    end

                    context "when HubEE fails while closing the case" do
                      before do
                        attempts = 0
                        allow(session).to receive(:close_case) do
                          attempts += 1
                          raise HubEE::Api::Error, "HubEE unreachable on PATCH" if attempts == 1
                        end
                      end

                      it "closes the case and the folder on the retry" do
                        expect { described_class.call(notification: notification_hash) }.to raise_error(HubEE::Api::Error)
                        described_class.call(notification: notification_hash)

                        expect(session).to have_received(:close_case).with(case_id: "1234", current_status: "SENT").twice
                        expect(session).to have_received(:close_folder).with(folder_id: "folder_uuid").once
                        expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
                      end
                    end
                  end

                  context "when the event is not a final status" do
                    it "does not remove hubee ids" do
                      expect {
                        interactor
                        shipment.reload
                      }.to not_change { shipment.hubee_folder_id }
                        .and not_change { shipment.hubee_case_id }
                    end
                  end
                end

                context "when the shipment is already closed" do
                  let!(:shipment) { create(:shipment, hubee_case_id: case_id, hubee_folder_id: nil, hubee_status: closed_status) }

                  let(:closed_status) { :done }

                  before do
                    allow(session).to receive(:close_case)
                  end

                  shared_examples "a notification for a closed shipment" do
                    it "does not close the case again" do
                      interactor

                      expect(session).not_to have_received(:close_case)
                    end

                    it "keeps the shipment status" do
                      expect { interactor }.not_to change { shipment.reload.hubee_status }
                    end

                    it "marks the event received and deletes the notification" do
                      expect(session).to receive(:update_event)
                      expect(session).to receive(:delete_notification)
                      interactor
                    end
                  end

                  context "when the same final status comes again" do
                    let(:status) { "DONE" }

                    it_behaves_like "a notification for a closed shipment"
                  end

                  context "when another final status comes" do
                    let(:status) { "REFUSED" }

                    it_behaves_like "a notification for a closed shipment"
                  end

                  context "when a non-final status comes" do
                    let(:status) { "IN_PROGRESS" }

                    it_behaves_like "a notification for a closed shipment"
                  end

                  context "when the shipment was refused" do
                    let(:closed_status) { :refused }
                    let(:status) { "DONE" }

                    it_behaves_like "a notification for a closed shipment"
                  end
                end
              end

              context "when the event is not processable" do
                let(:status) { "HUBEE_NOTIFIED" }

                it "does not update the shipment" do
                  expect { interactor }.not_to change { shipment.reload.hubee_status }
                end
              end
            end

            context "when the event is not a status update" do
              let(:action_type) { "ATTACH_DEPOSIT" }

              it_behaves_like "an ignored notification"
            end
          end

          context "when the event is not sent" do
            let(:event_status) { "RECEIVED" }

            it_behaves_like "an ignored notification"
          end
        end

        context "when the event is not fetch correctly" do
          let(:event_payload) { {"errors" => ["some error"]} }

          it_behaves_like "an ignored notification"
        end
      end

      context "when the notification is for a new folder" do
        let(:event_id) { nil }

        it_behaves_like "an ignored notification"
      end
    end

    context "when the notification is not for FormulaireQF" do
      let(:process_code) { "CertDC" }

      it "leaves the notification in the queue for its owner" do
        expect(session).not_to receive(:delete_notification)
        interactor
      end

      it "does not update the event" do
        expect(session).not_to receive(:update_event)
        interactor
      end
    end
  end

  describe "a status for a case whose shipment the app no longer finds" do
    subject(:process) { described_class.call(notification: {"caseId" => "case_uuid", "eventId" => "event_uuid", "processCode" => "FormulaireQF", "id" => "notification_uuid"}) }

    let!(:recipient) { create(:collectivity, siret: "21010034300016", last_status_at: 100.days.ago) }
    let!(:transmitter) { create(:collectivity, siret: "13002526500013", last_status_at: 100.days.ago) }

    let(:hubee) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1" }
    let(:new_status) { "SI_RECEIVED" }

    before do
      stub_hubee_token
      stub_hubee_case(id: "case_uuid", created_at: 31.days.ago, recipient_siret: "21010034300016")
      stub_request(:get, "#{hubee}/cases/case_uuid/events/event_uuid")
        .to_return(status: 200, body: {
          "actionType" => "STATUS_UPDATE",
          "caseCurrentStatus" => "SENT",
          "caseNewStatus" => new_status,
          "createDateTime" => 1.hour.ago.iso8601(3),
          "status" => "SENT",
          "transmitter" => {"type" => "SI", "companyRegister" => "13002526500013", "branchCode" => "75107"},
        }.to_json)
      stub_request(:post, "#{hubee}/cases/case_uuid/events").to_return(status: 201, body: {"id" => "closed_event_uuid"}.to_json)
      stub_request(:patch, "#{hubee}/cases/case_uuid/events/event_uuid").to_return(status: 204, body: "")
      stub_request(:delete, "#{hubee}/notifications/notification_uuid").to_return(status: 204, body: "")
    end

    def case_read
      a_request(:get, "#{hubee}/cases/case_uuid")
    end

    def event_receipt
      a_request(:patch, "#{hubee}/cases/case_uuid/events/event_uuid").with(body: {"status" => "RECEIVED"})
    end

    def notification_deletion
      a_request(:delete, "#{hubee}/notifications/notification_uuid")
    end

    shared_examples "a status that counts for no collectivité" do
      it "moves no last status date, marks the event received and deletes the notification" do
        expect { process }.not_to change { [recipient, transmitter].map { it.reload.last_status_at } }

        expect(event_receipt).to have_been_made.once
        expect(notification_deletion).to have_been_made.once
      end
    end

    %w[SI_RECEIVED DONE].each do |status|
      context "when the late status is #{status}" do
        let(:new_status) { status }

        it "counts as a status of the collectivité that received the case, not of the event's author" do
          expect { process }.not_to change { transmitter.reload.last_status_at }

          expect(recipient.reload.last_status_at).to be_within(1.minute).of(Time.current)
        end
      end
    end

    it "takes a collectivité that answers its old shipments late out of the silent ones" do
      recipient.update!(last_status_at: nil)
      create(:shipment, collectivity: recipient, hubee_case_id: "case_uuid", created_at: 45.days.ago)
      create(:shipment, collectivity: recipient, hubee_case_id: "other_case_uuid", created_at: 40.days.ago)
      Shipment.forget_hubee_ids

      expect { process }.to change { Collectivity.silent.to_a }.from([recipient]).to([])
    end

    context "when HubEE itself changes the status, not the collectivité" do
      let(:new_status) { "HUBEE_NOTIFIED" }

      it_behaves_like "a status that counts for no collectivité"
    end

    context "when no collectivité has the recipient's SIRET" do
      before do
        stub_hubee_case(id: "case_uuid", created_at: 31.days.ago, recipient_siret: "21350238800019")
      end

      it_behaves_like "a status that counts for no collectivité"
    end

    context "when HubEE refuses to give the case" do
      before do
        stub_request(:get, "#{hubee}/cases/case_uuid").to_return(status: 404, body: {"errors" => ["not found"]}.to_json)
      end

      it_behaves_like "a status that counts for no collectivité"

      context "when the status is final" do
        let(:new_status) { "DONE" }

        it_behaves_like "a status that counts for no collectivité"

        it "asks HubEE for the case once" do
          process

          expect(case_read).to have_been_made.once
        end
      end
    end

    context "when HubEE does not answer the case read, then answers" do
      before do
        stub_request(:get, "#{hubee}/cases/case_uuid").to_timeout
      end

      it "fails with nothing written and the notification kept, then counts the status on the retry" do
        expect { expect { process }.to raise_error(HubEE::Api::Error) }.not_to change { recipient.reload.last_status_at }
        expect(event_receipt).not_to have_been_made
        expect(notification_deletion).not_to have_been_made

        stub_hubee_case(id: "case_uuid", created_at: 31.days.ago, recipient_siret: "21010034300016")
        process

        expect(recipient.reload.last_status_at).to be_within(1.minute).of(Time.current)
        expect(notification_deletion).to have_been_made.once
      end
    end

    context "when HubEE answers the case read with a page that is no case" do
      before do
        stub_request(:get, "#{hubee}/cases/case_uuid").to_return(status: 200, body: "<html>Maintenance</html>")
      end

      it "fails as when HubEE does not answer, so the job is retried, with nothing written and the notification kept" do
        expect { expect { process }.to raise_error(HubEE::Api::Error) }.not_to change { recipient.reload.last_status_at }

        expect(event_receipt).not_to have_been_made
        expect(notification_deletion).not_to have_been_made
      end
    end

    context "when the app still finds the shipment" do
      before do
        create(:shipment, collectivity: recipient, hubee_case_id: "case_uuid")
      end

      it "does not ask HubEE for the case" do
        process

        expect(case_read).not_to have_been_made
        expect(notification_deletion).to have_been_made.once
      end
    end
  end

  describe "closing a shipment in HubEE on its final status" do
    subject(:process) { described_class.call(notification: {"caseId" => "case_uuid", "eventId" => "event_uuid", "processCode" => "FormulaireQF", "id" => "notification_uuid"}) }

    let!(:shipment) { create(:shipment, hubee_case_id: "case_uuid", hubee_folder_id: "folder_uuid", hubee_status: :sent) }

    let(:hubee) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1" }
    let(:event_answer) do
      {
        status: 200,
        body: {
          "actionType" => "STATUS_UPDATE",
          "caseCurrentStatus" => "SI_RECEIVED",
          "caseNewStatus" => new_status,
          "createDateTime" => event_created_at&.iso8601(3),
          "status" => "SENT",
        }.to_json,
      }
    end
    let(:event_created_at) { 1.hour.ago }
    let(:event_url) { "#{hubee}/cases/case_uuid/events/event_uuid" }
    let(:new_status) { "DONE" }

    before do
      stub_hubee_token
      stub_request(:get, event_url).to_return(event_answer)
      stub_request(:post, "#{hubee}/cases/case_uuid/events").to_return(status: 201, body: {"id" => "closed_event_uuid"}.to_json)
      stub_request(:patch, "#{hubee}/cases/case_uuid/events/event_uuid").to_return(status: 204, body: "")
      stub_request(:delete, "#{hubee}/notifications/notification_uuid").to_return(status: 204, body: "")
    end

    def closed_event
      a_request(:post, "#{hubee}/cases/case_uuid/events").with(body: hash_including("caseNewStatus" => "CLOSED"))
    end

    def folder_close
      a_request(:patch, "#{hubee}/folders/folder_uuid").with(body: {"globalStatus" => "CLOSED"})
    end

    def notification_deletion
      a_request(:delete, "#{hubee}/notifications/notification_uuid")
    end

    {
      "answers the status read with a 503" => {status: 503, body: {"errors" => ["unavailable"]}.to_json},
      "answers the status read with a 429" => {status: 429, body: {"errors" => ["too many requests"]}.to_json},
      "answers the status read with a maintenance page" => {status: 200, body: "<html>Maintenance</html>"},
    }.each do |failure, answer|
      context "when HubEE #{failure}, then gives the status" do
        before do
          stub_request(:get, event_url).to_return(answer, event_answer)
          stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 204, body: "")
        end

        it "keeps the notification and the shipment's status, then records the status on the retry" do
          expect { process }.to raise_error(HubEE::Api::Error)

          expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
          expect(closed_event).not_to have_been_made
          expect(a_request(:patch, event_url)).not_to have_been_made
          expect(notification_deletion).not_to have_been_made

          process

          expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
          expect(notification_deletion).to have_been_made.once
        end
      end
    end

    {
      "with a JSON body" => {"errors" => ["not found"]}.to_json,
      "with an HTML page" => "<html>Not Found</html>",
    }.each do |format, body|
      context "when HubEE refuses to give the status, #{format}" do
        before do
          stub_request(:get, event_url).to_return(status: 404, body:)
        end

        it "deletes the notification and leaves the shipment as it is, as a new read would get the same refusal" do
          process

          expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
          expect(closed_event).not_to have_been_made
          expect(notification_deletion).to have_been_made.once
        end
      end
    end

    describe "a final status for a case the app does not find" do
      let!(:shipment) { nil }

      before do
        allow(Sentry).to receive(:capture_message)
      end

      def no_shipment_alert
        have_received(:capture_message).with(
          "No shipment found for case_id: case_uuid, cannot delete folder.",
          fingerprint: ["hubee-notification-without-shipment", "case_uuid"]
        )
      end

      context "when HubEE created the case 31 days ago, so the app erased its id on purpose" do
        before do
          stub_hubee_case(id: "case_uuid", created_at: 31.days.ago)
        end

        it "closes the case with no alert, marks the event received and deletes the notification" do
          process

          expect(closed_event).to have_been_made.once
          expect(Sentry).not_to have_received(:capture_message)
          expect(a_request(:patch, "#{hubee}/cases/case_uuid/events/event_uuid").with(body: {"status" => "RECEIVED"})).to have_been_made.once
          expect(notification_deletion).to have_been_made.once
        end
      end

      context "when HubEE created the case 29 days ago, so the app should still know it" do
        before do
          stub_hubee_case(id: "case_uuid", created_at: 29.days.ago)
        end

        it "closes the case and alerts once per case" do
          process

          expect(closed_event).to have_been_made.once
          expect(Sentry).to no_shipment_alert
        end
      end

      context "when HubEE refuses to give the case" do
        before do
          stub_request(:get, "#{hubee}/cases/case_uuid").to_return(status: 404, body: {"errors" => ["not found"]}.to_json)
        end

        it "closes the case and alerts, as its age is unknown" do
          process

          expect(closed_event).to have_been_made.once
          expect(Sentry).to no_shipment_alert
        end
      end

      context "when HubEE gives the case with no creation date" do
        before do
          stub_hubee_case(id: "case_uuid", created_at: nil)
        end

        it "closes the case and alerts, as its age is unknown" do
          process

          expect(closed_event).to have_been_made.once
          expect(Sentry).to no_shipment_alert
        end
      end

      context "when HubEE does not answer the case read" do
        before do
          stub_request(:get, "#{hubee}/cases/case_uuid").to_timeout
        end

        it "fails before the CLOSED event, so the retry does not send it twice" do
          expect { process }.to raise_error(HubEE::Api::Error)

          expect(closed_event).not_to have_been_made
          expect(Sentry).not_to have_received(:capture_message)
        end
      end

      [503, 429].each do |code|
        context "when HubEE answers the case read with a #{code}" do
          before do
            stub_request(:get, "#{hubee}/cases/case_uuid").to_return(status: code, body: {"errors" => ["unavailable"]}.to_json)
          end

          it "fails before the CLOSED event with no alert, as HubEE is down, not refusing" do
            expect { process }.to raise_error(HubEE::Api::Error)

            expect(closed_event).not_to have_been_made
            expect(Sentry).not_to no_shipment_alert
          end
        end
      end
    end

    context "when HubEE refuses the folder close, then accepts it" do
      before do
        stub_request(:patch, "#{hubee}/folders/folder_uuid")
          .to_return({status: 400, body: {"errors" => ["refused"]}.to_json}, {status: 204, body: ""})
      end

      it "records the final status, keeps the folder id and the notification for the retry" do
        expect { process }.to raise_error(HubEE::Api::Refused)

        expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: "folder_uuid")
        expect(notification_deletion).not_to have_been_made
      end

      it "closes only the folder on the retry, then erases its id and deletes the notification" do
        suppress(HubEE::Api::Refused) { process }
        process

        expect(closed_event).to have_been_made.once
        expect(folder_close).to have_been_made.twice
        expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
        expect(notification_deletion).to have_been_made.once
      end
    end

    context "when a non-final status comes for a final shipment whose folder is still to close" do
      let!(:shipment) { create(:shipment, hubee_case_id: "case_uuid", hubee_folder_id: "folder_uuid", hubee_status: :done) }

      let(:new_status) { "IN_PROGRESS" }

      it "keeps the final status, so the retry of the final status does not close the case again" do
        process

        expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: "folder_uuid")
      end
    end

    describe "giving up a close HubEE refuses 24 h after the final status" do
      let(:event_created_at) { 25.hours.ago }

      before do
        allow(Sentry).to receive(:capture_message)
      end

      def given_up_alert(left_open, fingerprint: ["hubee-close-given-up", shipment.id], extra: {reference: shipment.reference, case_id: "case_uuid", folder_id: "folder_uuid", hubee_code: 400})
        have_received(:capture_message).with(
          "HubEE still refuses to close the #{left_open} of a shipment 24 h after its final status: close it by hand in HubEE",
          fingerprint:,
          extra:
        )
      end

      def any_given_up_alert
        have_received(:capture_message).with(anything, hash_including(fingerprint: array_including("hubee-close-given-up")))
      end

      shared_examples "a given-up close" do
        it "records the final status, erases the folder id, marks the event received and deletes the notification" do
          process

          expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: nil)
          expect(a_request(:patch, "#{hubee}/cases/case_uuid/events/event_uuid").with(body: {"status" => "RECEIVED"})).to have_been_made.once
          expect(notification_deletion).to have_been_made.once
        end
      end

      context "when HubEE refuses the CLOSED event" do
        before do
          stub_request(:post, "#{hubee}/cases/case_uuid/events").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
          stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 204, body: "")
        end

        it_behaves_like "a given-up close"

        it "still closes the folder once" do
          process

          expect(folder_close).to have_been_made.once
        end

        it "alerts once per shipment that its case stays open" do
          process

          expect(Sentry).to given_up_alert("case")
        end

        context "when HubEE refuses the folder close too" do
          before do
            stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
          end

          it_behaves_like "a given-up close"

          it "alerts that the case and the folder stay open" do
            process

            expect(Sentry).to given_up_alert("case and folder")
          end
        end

        context "when HubEE does not answer the folder close" do
          before do
            stub_request(:patch, "#{hubee}/folders/folder_uuid").to_timeout
          end

          it "fails with nothing written and no alert, so the next pass gives up again" do
            expect { process }.to raise_error(HubEE::Api::Error)

            expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
            expect(notification_deletion).not_to have_been_made
            expect(Sentry).not_to any_given_up_alert
          end
        end

        context "when HubEE answers the folder close with a 503" do
          before do
            stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 503, body: "<html>Service Unavailable</html>")
          end

          it "fails with nothing written and no alert, as HubEE is down, not refusing" do
            expect { process }.to raise_error(HubEE::Api::Error)

            expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
            expect(Sentry).not_to any_given_up_alert
          end
        end

        context "when the event has no creation date" do
          let(:event_created_at) { nil }

          it_behaves_like "a given-up close"
        end

        context "when there is no shipment for the case" do
          let!(:shipment) { nil }

          before do
            stub_hubee_case(id: "case_uuid", created_at: 1.day.ago)
          end

          it "alerts once per case that it stays open, and deletes the notification" do
            process

            expect(Sentry).to given_up_alert("case", fingerprint: ["hubee-close-given-up", "case_uuid"], extra: {reference: nil, case_id: "case_uuid", folder_id: nil, hubee_code: 400})
            expect(notification_deletion).to have_been_made.once
          end
        end
      end

      context "when HubEE refuses the folder close" do
        before do
          stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
        end

        it_behaves_like "a given-up close"

        it "alerts once per shipment that its folder stays open" do
          process

          expect(Sentry).to given_up_alert("folder")
        end
      end

      context "when HubEE answers the folder close of a final shipment with a 429" do
        let!(:shipment) { create(:shipment, hubee_case_id: "case_uuid", hubee_folder_id: "folder_uuid", hubee_status: :done) }

        before do
          stub_request(:patch, "#{hubee}/folders/folder_uuid").to_return(status: 429, body: {"errors" => ["too many requests"]}.to_json)
        end

        it "fails, so the close is retried, with the folder id kept and no alert" do
          expect { process }.to raise_error(HubEE::Api::Error)

          expect(shipment.reload).to have_attributes(hubee_status: "done", hubee_folder_id: "folder_uuid")
          expect(Sentry).not_to any_given_up_alert
        end
      end

      context "when the final status is 23 h old" do
        let(:event_created_at) { 23.hours.ago }

        before do
          stub_request(:post, "#{hubee}/cases/case_uuid/events").to_return(status: 400, body: {"errors" => ["refused"]}.to_json)
        end

        it "fails, so the close is retried, with no alert" do
          expect { process }.to raise_error(HubEE::Api::Refused)

          expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
          expect(Sentry).not_to any_given_up_alert
        end
      end

      context "when HubEE does not answer the CLOSED event" do
        before do
          stub_request(:post, "#{hubee}/cases/case_uuid/events").to_timeout
        end

        it "fails, so the close is retried, with nothing written and no alert" do
          expect { process }.to raise_error(HubEE::Api::Error)

          expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
          expect(Sentry).not_to any_given_up_alert
        end
      end

      context "when HubEE answers the CLOSED event with a 503" do
        before do
          stub_request(:post, "#{hubee}/cases/case_uuid/events").to_return(status: 503, body: "<html>Service Unavailable</html>")
        end

        it "fails, so the close is retried, with nothing written and no alert" do
          expect { process }.to raise_error(HubEE::Api::Error)

          expect(shipment.reload).to have_attributes(hubee_status: "sent", hubee_folder_id: "folder_uuid")
          expect(Sentry).not_to any_given_up_alert
        end
      end
    end
  end
end
