RSpec.describe HubEE::Api::EncryptedDetails do
  describe "the developers' keys in config/gpg/recipients" do
    let(:recipient_files) { Dir[described_class::RECIPIENTS.join("*.asc")] }
    let(:gpg_home) { Dir.mktmpdir("recipients-gpg") }

    after do
      Open3.capture2e("gpgconf", "--homedir", gpg_home, "--kill", "gpg-agent")
      FileUtils.rm_rf(gpg_home)
    end

    it "can still be encrypted to in 30 days, so a key is renewed before one expired key leaves every refusal without details" do
      in_30_days = 30.days.from_now.utc.strftime("%Y%m%dT%H%M%S")

      _block, errors, status = Open3.capture3(
        "gpg", "--homedir", gpg_home, "--batch", "--faked-system-time", in_30_days,
        "--armor", "--encrypt", "--trust-model", "always",
        *recipient_files.flat_map { |file| ["--recipient-file", file] },
        stdin_data: "{}"
      )

      expect(recipient_files).not_to be_empty
      expect(status).to be_success, errors
    end
  end
end
