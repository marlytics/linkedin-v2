require "spec_helper"

describe "Get OAuth2 Access Token" do
  code = "dummy_code"
  client_id = "dummy_client_id"
  client_secret = "dummy_client_secret"
  redirect_uri = "http://lvh.me:5000"

  before(:example) do
    LinkedIn.configure do |config|
      config.client_id     = client_id
      config.client_secret = client_secret
      config.redirect_uri  = redirect_uri
    end
  end
  subject { LinkedIn::OAuth2.new }

  shared_examples "Success Access Token Fetch" do |*args|
    it "Returns an access token object" do
      VCR.use_cassette("access token success") do
        expect(subject.get_access_token(*args)).to be_kind_of LinkedIn::AccessToken
      end
    end

    it "Sets the AcessToken object" do
      VCR.use_cassette("access token success") do
        subject.get_access_token(*args)
        expect(subject.access_token).to be_kind_of LinkedIn::AccessToken
      end
    end

    it "Generated an access token string" do
      VCR.use_cassette("access token success") do
        subject.get_access_token(*args)
        expect(subject.access_token.token).to be_kind_of String
      end
    end
  end

  shared_examples "Raises InvalidRequest" do |*args|
    it "Raises InvalidRequest" do
      expect{subject.get_access_token(*args)}.to raise_error(LinkedIn::InvalidRequest, msg)
    end

    it "Has no AccessToken object set" do
      expect(subject.access_token).to be_nil
    end
  end

  context "When a auth_code is provided" do
    include_examples "Success Access Token Fetch", code
  end

  context "When exchanging the code for a token" do
    it "sends client credentials in the request body, not a Basic auth header" do
      token_url = LinkedIn.config.site + LinkedIn.config.token_url
      stub = stub_request(:post, token_url)
        .with { |req|
          body = URI.decode_www_form(req.body).to_h
          body["client_id"] == client_id &&
            body["client_secret"] == client_secret &&
            req.headers["Authorization"].nil?
        }
        .to_return(status: 200,
                   body: '{"access_token":"dummy_token","expires_in":5184000}',
                   headers: {"Content-Type" => "application/json"})

      subject.get_access_token(code)

      expect(stub).to have_been_requested
    end
  end

  context "When no code is given" do
    let(:msg) {LinkedIn::ErrorMessages.no_auth_code}
    include_examples "Raises InvalidRequest"
  end

  context "When redirect_uri is not configured and not passed in" do
    before(:example) do
      LinkedIn.configure { |config| config.redirect_uri = nil }
    end
    let(:msg) {LinkedIn::ErrorMessages.redirect_uri}
    include_examples "Raises InvalidRequest", code
  end

  context "When redirect_uri is configured and not passed in" do
    before(:example) do
      LinkedIn.configure { |config| config.redirect_uri = redirect_uri }
    end
    include_examples "Success Access Token Fetch", code
  end

  context "When redirect_uri is passed in" do
    include_examples "Success Access Token Fetch", code, {redirect_uri: redirect_uri}
  end

  context "When redirect_uri was previously set by auth_code_url" do
    before(:example) do
      LinkedIn.configure { |config| config.redirect_uri = nil }
      subject.auth_code_url(redirect_uri: redirect_uri)
    end
    include_examples "Success Access Token Fetch", code
  end

  context "When redirect_uri does not match previous setting" do
    let(:msg) {LinkedIn::ErrorMessages.redirect_uri_mismatch}
    include_examples "Raises InvalidRequest", code, {redirect_uri: "different"}
  end

  context "When the service is unavailable" do
    let(:msg) { /temporarily_unavailable/ }
    it "raises an OAuthError" do
      VCR.use_cassette("unavailable") do
        expect {subject.get_access_token(code)}.to raise_error(LinkedIn::OAuthError, msg)
      end
    end
  end

  context "When the request is invalid" do
    let(:msg) { /invalid_request/ }
    it "raises an OAuthError" do
      VCR.use_cassette("bad code") do
        expect {subject.get_access_token(code)}.to raise_error(LinkedIn::OAuthError, msg)
      end
    end
  end
end
