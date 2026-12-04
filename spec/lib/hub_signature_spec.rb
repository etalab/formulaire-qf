# frozen_string_literal: true

require "rails_helper"

RSpec.describe HubSignature do
  describe "#valid?" do
    subject { described_class.new(value, body) }

    let(:verify_token) { Settings.credentials.webhook_verify_token }

    context "without body nor value" do
      let(:body) { nil }
      let(:value) { nil }

      it { is_expected.not_to be_valid }
    end

    context "with a value well formed" do
      let(:value) { "sha256=#{OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new("sha256"), verify_token, payload)}" }
      let(:payload) { "whatever" }

      context "when body is the payload used to create the HMAC signature" do
        let(:body) { payload }

        it { is_expected.to be_valid }
      end

      context "when body is not the payload used to create the HMAC signature" do
        let(:body) { "whatever else" }

        it { is_expected.not_to be_valid }
      end
    end

    context "when no verify token is configured" do
      let(:body) { "whatever" }
      let(:value) { "sha256=#{"0" * 64}" }

      before { allow(Settings.credentials).to receive(:webhook_verify_token).and_return(nil) }

      it "refuses to check the signature" do
        expect { subject.valid? }.to raise_error(KeyError)
      end
    end
  end
end
