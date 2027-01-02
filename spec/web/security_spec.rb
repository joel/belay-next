# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe "who may do what" do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  let(:clock) { TurnedClock.new }
  let(:demo) { Belay::Web::Demo.new(clock:) }
  let(:door) { Belay::Web::Door.new(@folder, clock:) }
  let(:settings) { {} }
  let(:app) { page_for(demo, door:, **settings) }
  let(:browser) { Browser.new(app) }
  let(:password) { "a horse in the attic" }

  def sign_in(browser = self.browser, with: password) = browser.post("/login", {"password" => with})

  describe "the first visit" do
    it "needs the code from the server, and then sets the password" do
      browser.get("/")
      expect(browser.last["location"]).to eq "/setup"
      browser.post("/setup", {"code" => "0000-0000-0000-0000", "password" => password, "again" => password})
      expect([browser.last.status, door.account?]).to eq [403, false]
      browser.post("/setup", {"code" => door.setup_code, "password" => "short", "again" => "short"})
      expect([browser.last.status, browser.text]).to match [422, /at least 10 characters/]
      browser.post("/setup", {"code" => door.setup_code, "password" => password, "again" => "#{password}!"})
      expect(browser.last.status).to eq 422
      browser.post("/setup", {"code" => door.setup_code, "password" => password, "again" => password})
      expect(browser.follow.status).to eq 200
      expect(browser.text).to include "on their way"
    end

    it "says that other apps at the same name would see the sign-in, until the page has a name" do
      expect(browser.get("/setup").body).to include "BELAY_URL"
      named = Browser.new(page_for(demo, door:, url: "https://belay.test"))
      expect(named.get("/setup").body).not_to include "BELAY_URL"
    end

    it "is over once there is a password" do
      door.claim(password)
      expect(browser.get("/setup")["location"]).to eq "/"
      expect(browser.post("/setup", {"code" => "", "password" => "another password", "again" => "another password"})["location"]).to eq "/"
      expect(door.password?(password)).to be true
    end
  end

  describe "signing in" do
    before { door.claim(password) }

    it "is needed for every page and every button" do
      %w[/ /history /plugins /pulse /account /runs/38 /services/tasks /services/tasks/update /nope].each do |path|
        expect(browser.get(path)["location"]).to start_with("/login"), path
      end
      %w[/all/check /all/works_again /services/tasks/update /services/tasks/pause /account].each do |path|
        expect(browser.post(path)["location"]).to eq("/login"), path
      end
      expect(demo.call(:service, service: "tasks")[:paused]).to be false
    end

    it "leads to the page that was asked for" do
      browser.get("/runs/38")
      browser.follow
      browser.press("/login", password:)
      expect(browser.last["location"]).to eq "/runs/38"
    end

    it "never leads to another site" do
      ["https://evil.example", "//evil.example", "/\\evil.example", "/%0d%0aSet-Cookie:x", "javascript:alert(1)", "/a//evil.example", "/?x=1", "/login\nx"].each do |back|
        visitor = Browser.new(app)
        visitor.post("/login", {"password" => password, "back" => back})
        expect(visitor.last["location"]).to match(%r{\A/(?![/\\])[^\r\n]*\z}), back
        expect(visitor.last["location"]).not_to include("evil.example") unless back.start_with?("/a")
        visitor.post("/look", {"look" => "dark", "back" => back})
        expect(visitor.last["location"]).to match(%r{\A/(?![/\\])}), back
      end
    end

    it "gives a cookie that no script and no other site can use" do
      sign_in
      expect(browser.last.headers["set-cookie"].first).to match(/\Abelay=[\w-]{43}; Path=\/; Max-Age=2592000; HttpOnly; SameSite=Strict\z/)
    end

    it "ends on the server too" do
      sign_in
      session = browser.cookies["belay"]
      browser.post("/logout")
      expect(browser.cookies).not_to include("belay")
      expect(door.knows?(session)).to be false
    end

    it "slows down whoever guesses, and nobody else" do
      8.times { expect(sign_in(with: "a wrong password").status).to eq 403 }
      expect(sign_in.status).to eq 429
      expect(sign_in(Browser.new(app, address: "192.0.2.77")).status).to eq 303
    end

    it "lets the owner's browser in while strangers guess from the same address" do
      sign_in
      browser.post("/logout")
      stranger = Browser.new(app)
      9.times { sign_in(stranger, with: "a wrong password") }
      expect(sign_in(stranger).status).to eq 429
      expect(sign_in.status).to eq 303
    end

    # A strict cookie does not travel with a link from a message, so the page asks itself for the address once more.
    it "follows a link from elsewhere without asking for the password again" do
      expect(browser.get("/runs/38", "HTTP_SEC_FETCH_SITE" => "cross-site")["refresh"]).to eq "0;url=/runs/38?once=1"
      expect(browser.get("/runs/38", "HTTP_SEC_FETCH_SITE" => "same-origin")["location"]).to eq "/login?back=%2Fruns%2F38"
    end

    it "asks itself only once, also when the browser says each time that the visit is from elsewhere" do
      there = {"HTTP_SEC_FETCH_SITE" => "cross-site"}
      expect(browser.get("/runs/38?once=1", **there)["location"]).to eq "/login?back=%2Fruns%2F38&once=1"
      form = browser.get("/login?back=%2Fruns%2F38&once=1", **there)
      expect([form.status, form["refresh"]]).to eq [200, nil]
      expect(form.body).to include('name="back"', 'value="/runs/38"')
      expect(browser.get("/login", **there)["refresh"]).to eq "0;url=/login?once=1"
      expect(browser.get("/login?once=1", **there)["refresh"]).to be_nil
      expect(browser.get("/?once=1", **there)["location"]).to eq "/login?once=1"
    end
  end

  describe "a new password" do
    before { door.claim(password) && sign_in }

    it "needs the old one, and signs out every other browser" do
      other = Browser.new(app, address: "192.0.2.11").tap { sign_in(it) }
      browser.post("/account", {"current" => "a wrong password", "password" => "a mouse in the cellar", "again" => "a mouse in the cellar"})
      expect(browser.last.status).to eq 403
      browser.post("/account", {"current" => password, "password" => "a mouse in the cellar", "again" => "a mouse in the cellar"})
      expect(browser.follow.status).to eq 200
      expect(other.get("/")["location"]).to eq "/login"
      expect(door.password?("a mouse in the cellar")).to be true
    end
  end

  describe "a button" do
    before { door.claim(password) && sign_in }

    it "works only from Belay's own pages" do
      [{"HTTP_ORIGIN" => "https://evil.example"}, {"HTTP_ORIGIN" => "null"}, {"HTTP_ORIGIN" => "http://belay.test.evil.example"}, {"HTTP_ORIGIN" => nil}, {"HTTP_ORIGIN" => nil, "HTTP_SEC_FETCH_SITE" => "cross-site"}].each do |headers|
        browser.post("/services/tasks/pause", {}, **headers)
        expect(browser.last.status).to eq(403), headers.inspect
      end
      expect(demo.call(:service, service: "tasks")[:paused]).to be false
      expect(browser.post("/services/tasks/pause", {}, "HTTP_ORIGIN" => nil, "HTTP_SEC_FETCH_SITE" => "same-origin").status).to eq 303
    end

    it "does nothing when its address is only opened" do
      %w[/services/tasks/pause /services/tasks/skip /all/check /logout].each { |path| expect(browser.get(path).status).to eq(404), path }
    end

    it "is checked for every way of writing, not only POST" do
      %w[PUT DELETE PATCH].each do |method|
        answer = app.call(Rack::MockRequest.env_for("/services/tasks/pause", :method => method, "HTTP_ORIGIN" => "https://evil.example"))
        expect(answer.first).to eq 403
      end
    end
  end

  context "with an address of its own behind https" do
    let(:settings) { {url: "https://belay.example.org", proxies: 1} }

    before { door.claim(password) }

    it "believes only that address" do
      expect(browser.post("/login", {"password" => password}).status).to eq 403 # the host of the request does not help
      expect(browser.post("/login", {"password" => password}, "HTTP_ORIGIN" => "https://belay.example.org").status).to eq 303
      expect(browser.cookies.keys).to contain_exactly("__Host-belay", "__Host-belay-known")
      expect(browser.last.headers["set-cookie"]).to all(end_with("; Secure"))
    end

    it "counts the visitor in front of the proxy, and not what the visitor invents" do
      guess = lambda do |forwarded|
        browser.post("/login", {"password" => "a wrong password"}, "HTTP_ORIGIN" => "https://belay.example.org", "HTTP_X_FORWARDED_FOR" => forwarded).status
      end
      codes = Array.new(9) { |i| guess.call("203.0.113.#{i}, 198.51.100.7") }
      expect(codes).to eq [403] * 8 + [429]
      expect(guess.call("203.0.113.1, 198.51.100.8")).to eq 403
    end
  end

  it "puts the same strict headers on every answer" do
    door.claim(password)
    answers = [browser.get("/"), browser.get("/login"), browser.get("/assets/belay.css"), browser.get("/assets/nope"), browser.get("/healthz"), browser.post("/login", {}, "HTTP_ORIGIN" => "https://evil.example"), browser.post("/login", {"password" => "\xFF"})]
    answers.each do |answer|
      expect(answer["content-security-policy"]).to include("default-src 'none'", "script-src 'self'", "style-src 'self'", "frame-ancestors 'none'", "form-action 'self'").and not_include("unsafe")
      expect(answer.headers).to include("x-content-type-options" => "nosniff", "x-frame-options" => "DENY", "referrer-policy" => "same-origin")
    end
    expect(browser.get("/login")["cache-control"]).to eq "no-store"
  end

  it "does not trip over nonsense" do
    door.claim(password)
    expect(browser.post("/login", {"password" => "x" * 30_000}).status).to eq 400
    expect(browser.post("/login", {"password" => "a\0b"}).status).to eq 400
    expect(browser.post("/login", {"password" => "x"}, "CONTENT_TYPE" => "multipart/form-data; boundary=x").status).to eq 400
    expect(app.call(Rack::MockRequest.env_for("/login", :method => "POST", :input => "password[a]=1&password[b]=2", "HTTP_ORIGIN" => "http://belay.test", "HTTP_HOST" => "belay.test", "CONTENT_TYPE" => "application/x-www-form-urlencoded")).first).to eq 403
    expect(browser.get("/login?back=%FF").status).to eq 400
    expect(browser.get("/login", "QUERY_STRING" => "back=%zz").status).to eq 400
    expect(browser.get("/services/%FF").status).to eq 303
    expect(browser.get("/", "HTTP_COOKIE" => "belay=%FF%00; belay-look=<b>").status).to eq 303
    expect(browser.get("/assets/../door.rb").status).to eq 404
    expect(browser.get("/assets/%2e%2e/door.rb").status).to eq 404
  end
end

RSpec.describe Belay::Web::Settings do
  it "reads the variables of the first generation" do
    settings = described_class.from("BELAY_URL" => "https://Belay.example.org/", "BELAY_PROXIES" => "2", "BELAY_PORT" => "9000")
    expect(settings).to have_attributes(url: "https://belay.example.org", proxies: 2, port: 9000, host: "0.0.0.0", data: "/data", socket: "/run/belay/engine.sock", secure?: true)
  end

  it "says what is wrong with them" do
    expect { described_class.from("BELAY_URL" => "belay.example.org") }.to raise_error(Belay::Fail, /must look like/)
    expect { described_class.from("BELAY_PROXIES" => "one") }.to raise_error(Belay::Fail, /whole numbers/)
  end
end
