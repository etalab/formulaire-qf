require "rake"

RSpec.describe "hubee:replay_folder" do
  subject(:replay) { Rake::Task["hubee:replay_folder"].execute(Rake::TaskArguments.new([:path], [details_file.path])) }

  let(:folders_url) { "https://api.bas.hubee.numerique.gouv.fr/teledossiers/v1/folders" }
  let(:request_body) do
    {
      "processCode" => "FormulaireQF",
      "externalId" => "Formulaire-QF-ABCDEF1234567",
      "applicant" => {"firstName" => "David", "lastName" => "Heinemeier Hansson"},
      "cases" => [
        {
          "recipient" => {"companyRegister" => "21040107100019", "branchCode" => "04107", "type" => "SI"},
          "externalId" => "Formulaire-QF-ABCDEF1234567-01",
        },
      ],
      "attachments" => [
        {"fileName" => "FormulaireQF.json", "type" => "FormulaireQF", "size" => 683, "mimeType" => "application/json", "recipients" => ["Formulaire-QF-ABCDEF1234567-01"]},
      ],
    }
  end
  let(:details_file) do
    Tempfile.new("details").tap do |file|
      file.write({"request_body" => request_body, "response_code" => 422, "response_body" => "refused"}.to_json)
      file.flush
    end
  end

  before(:context) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("hubee:replay_folder")
  end

  before do
    stub_hubee_token
    stub_hubee_delete_folder
  end

  context "outside development" do
    before { stub_hubee_create_folder }

    it "stops before calling HubEE, as a folder created in production would reach the collectivité" do
      expect { replay }.to raise_error(SystemExit).and output(/development only/).to_stderr

      expect(a_request(:post, folders_url)).not_to have_been_made
    end
  end

  context "in development" do
    before { allow(Rails.env).to receive(:development?).and_return(true) }

    context "when HubEE creates the folder" do
      before { stub_hubee_create_folder }

      it "sends HubEE exactly the folder that was refused" do
        expect { replay }.to output.to_stdout

        expect(a_request(:post, folders_url).with(body: request_body)).to have_been_made.once
      end

      it "prints HubEE's answer" do
        expect { replay }.to output(/HubEE answered 200: .*3fa85f64-5717-4562-b3fc-2c963f66afa6/).to_stdout
      end

      it "deletes the folder just after, so the test environment keeps no copy of the parent's folder" do
        expect { replay }.to output.to_stdout

        expect(a_request(:delete, "#{folders_url}/3fa85f64-5717-4562-b3fc-2c963f66afa6")).to have_been_made.once
      end
    end

    context "when HubEE creates the folder but refuses to delete it" do
      before do
        stub_hubee_create_folder
        stub_request(:delete, "#{folders_url}/3fa85f64-5717-4562-b3fc-2c963f66afa6").to_return(status: 500, body: "")
      end

      it "fails with the folder to delete by hand, as the test environment still holds the parent's identity" do
        expect { replay }.to raise_error(SystemExit)
          .and output(/3fa85f64-5717-4562-b3fc-2c963f66afa6/).to_stderr
          .and output.to_stdout
      end
    end

    context "when HubEE refuses the folder again" do
      before do
        stub_request(:post, folders_url).to_return(status: 422, body: {"errors" => ["Le destinataire n'a pas d'abonnement actif"]}.to_json)
      end

      it "prints HubEE's answer and deletes nothing" do
        expect { replay }.to output(/HubEE answered 422: .*abonnement actif/).to_stdout

        expect(a_request(:delete, /#{folders_url}/)).not_to have_been_made
      end
    end
  end
end
