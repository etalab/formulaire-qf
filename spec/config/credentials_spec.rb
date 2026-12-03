require "rails_helper"

RSpec.describe "Credentials in the test environment" do
  it "come from no encrypted file, so a local key can neither break nor feed the tests" do
    expect(Rails.application.credentials.content_path).not_to exist
  end
end
