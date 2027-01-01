# frozen_string_literal: true

RSpec.describe Belay::Redaction do
  def hide(text) = described_class.hide(text)

  {
    "a variable" => "DB_PASSWORD=hunter2",
    "a short name" => "DB_PASS=hunter2",
    "another short name" => "MYSQL_PWD=hunter2",
    "a name with a dash" => "api-key: hunter2",
    "a name in camel case" => "dbPass: hunter2",
    "an application key" => "APP_KEY=base64:hunter2==",
    "JSON" => '{"api_key":"hunter2","port":80}',
    "a quoted value with spaces" => 'password: "my hunter2 is long"',
    "a pair in quotes with spaces" => '["DB_PASSWORD=my hunter2 is long"]',
    "a Ruby hash" => '"secret" => "hunter2"',
    "a header" => "Authorization: Bearer hunter2",
    "a header with a login" => "authorization: Basic hunter2==",
    "a login in an address" => "postgres://app:hunter2@db/app",
    "a password without a user" => "redis://:hunter2@cache:6379",
    "a password with an at sign" => "postgres://app:hun@hunter2@db/app",
    "an option" => "redis-server --requirepass hunter2",
    "an option in a list" => '["redis-server","--requirepass","hunter2"]',
    "an option with an equals sign" => "--admin-password=hunter2"
  }.each do |what, text|
    it "hides the value of #{what}" do
      expect(hide(text)).to include("[hidden]")
      expect(hide(text)).not_to include("hunter2")
    end
  end

  it "knows secrets by their looks, whatever they are called" do
    found = ["12345678901:#{"Ab1_" * 9}", "ghp_#{"a1B2" * 9}", "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2ln",
      "-----BEGIN PRIVATE KEY-----\nMIIE\n-----END PRIVATE KEY-----"]
    found.each { expect(hide("it said #{it} and stopped")).to eq "it said [hidden] and stopped" }
  end

  it "leaves the rest as it was, so that a log stays useful" do
    text = "GET http://photos.example.org:8080/a?page=2 200\nDB_HOST=db PORT=80 compass: north\nbypass=on, passed: 12 tests\nsha256:#{"ab" * 32}"
    expect(hide(text)).to eq text
    expect(hide("postgres://app:hunter2@db/app is down")).to eq "postgres://app:[hidden]@db/app is down"
    expect(hide('{"token":"hunter2","port":80}')).to eq '{"token":"[hidden]","port":80}'
  end

  it "changes nothing the second time" do
    once = hide("DB_PASS=a redis://:b@host --password c token: 'd e' Authorization: Bearer f")
    expect(hide(once)).to eq once
  end

  it "finds a password with a slash in an address" do
    expect(hide("cannot reach postgres://u:ab/cd@db:5432/x")).to eq "cannot reach postgres://u:[hidden]@db:5432/x"
  end

  it "survives text that is broken or has no spaces" do
    expect(hide("password=\xFFabc".b)).to eq "password=[hidden]"
    expect(hide(nil)).to eq ""
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    hide("a_" * 100_000 + "=" + "b:" * 100_000)
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 2
  end

  it "says which names probably hold a secret" do
    expect(%w[DB_PASSWORD SECRET_KEY_BASE SMTP_PASS GITHUB_TOKEN APP_KEY].map { described_class.secret_name?(it) }).to all be true
    expect(%w[DB_HOST COMPASS_URL KEYBOARD PASSENGERS].map { described_class.secret_name?(it) }).to all be false
  end
end
