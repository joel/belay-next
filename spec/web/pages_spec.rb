# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe "the pages" do
  answers = {
    overview: APIShape::OVERVIEW, service: APIShape::DETAIL, run: APIShape::RUN,
    plugins: {installed: APIShape.list(APIShape::INSTALLED), messengers: APIShape.list(APIShape::MESSENGER)},
    market: APIShape::MARKET, plugin: APIShape::PLUGIN
  }
  let(:clock) { TurnedClock.new }
  let(:demo) { Belay::Web::Demo.new(clock:) }
  let(:browser) { Browser.new(page_for(demo)) }

  def service(id) = demo.call(:service, service: id)

  # The address of every link and form of the page that is open.
  def ways = browser.last.body.scan(/(?:href|action)="(\/[^"]*)"/).flatten.uniq

  %i[everyday calm halted empty many].each do |scene|
    it "opens everything that can be reached in the scene #{scene}" do
      demo = Belay::Web::Demo.new(scene:, clock:)
      browser = Browser.new(page_for(demo))
      seen, ahead = [], ["/"]
      while (path = ahead.shift)
        seen << path
        expect(browser.get(path).status).to eq(200), "#{path} answers #{browser.last.status}"
        next unless browser.last.body.start_with?("<!doctype html>")
        expect(browser.last.body).not_to match(/ style=|<style|<script>| on[a-z]+="/i), path
        ids = browser.last.body.scan(/ id="([^"]+)"/).flatten
        expect(ids.tally.select { |_, times| times > 1 }).to be_empty, "#{path} has the same id twice"
        ahead |= browser.last.body.scan(/<a[^>]* href="(\/[^"#]*)"/).flatten - seen
      end
      expect(seen).to include("/history", "/plugins")
    end
  end

  def self.nullable(shape)
    case shape
    when APIShape::Maybe, APIShape::List then nullable(shape.shape)
    when Hash then shape.flat_map { |key, inner| (inner.is_a?(APIShape::Maybe) ? [key] : []) + nullable(inner) }
    else []
    end
  end

  def without(fact, answer, shape)
    case shape
    when APIShape::Maybe then answer && without(fact, answer, shape.shape)
    when APIShape::List then answer.map { without(fact, it, shape.shape) }
    when Hash
      answer.to_h do |key, value|
        gone = key == fact && shape[key].is_a?(APIShape::Maybe)
        [key, gone ? nil : without(fact, value, shape[key])]
      end
    else answer
    end
  end

  # "A missing fact is null", says the contract. The demo knows nearly everything, so here it forgets one thing at a time.
  # These three are left out, because the status or a button promises them.
  (answers.values.flat_map { nullable(it) }.uniq - %i[next slot back]).each do |fact|
    it "can do without #{fact}" do
      forgetful = ->(action, **arguments) { without(fact, demo.call(action, **arguments), answers[action]) }
      browser = Browser.new(page_for(forgetful))
      demo.call(:overview)[:services].each do |service|
        ["", *service[:can].intersection(%w[update adopt drill go_back]).map { "/#{it}" }].each do |page|
          expect(browser.get("/services/#{service[:id]}#{page}").status).to eq(200), "#{service[:id]}#{page}"
        end
      end
      offered = Belay::Web::Demo.new(clock:).call(:market)[:plugins].map { "/plugins/#{it[:registry]}/#{it[:name]}" }
      ["/", "/history", "/plugins", *offered, *demo.call(:overview)[:history].map { "/runs/#{it[:id]}" }].each { |path| expect(browser.get(path).status).to eq(200), path }
    end
  end

  it "answers the one question first" do
    browser.get("/")
    expect(browser.text).to include("Three updates are on their way. Four wait for you.", "Next is Tasks, tomorrow at 10:30.")
    browser = Browser.new(page_for(Belay::Web::Demo.new(scene: :calm, clock:)))
    browser.get("/")
    expect(browser.text).to include("Everything is up to date.")
  end

  it "never says up to date next to an error" do
    browser.get("/services/names")
    expect(browser.text).to include("The registry did not answer.").and not_include("Up to date")
  end

  it "shows exactly the buttons that the engine offers" do
    demo.call(:overview)[:services].each do |service|
      browser.get("/services/#{service[:id]}")
      offered = ways.filter_map { it[%r{\A/services/#{service[:id]}/(\w+)\z}, 1] }
      expect(offered).to match_array(service[:can]), service[:id]
    end
  end

  describe "an update" do
    it "is explained, confirmed with the steps, and then followed" do
      browser.get("/services/paperwork/update")
      expect(browser.text).to include("SMTP_HOST renamed to MAIL_HOST", "The button below approves exactly these", "Approve the change and update")
      browser.press("/services/paperwork/update")
      expect(browser.last.status).to eq 303
      browser.follow
      expect(browser.text).to include("Updating Paperwork to 3.0.1", "Downloading the new version.")
    end

    it "shows the new offer when it has changed since" do
      coming = service("tasks")[:next]
      browser.post("/services/tasks/update", {"release" => coming[:release], "approval" => "what was there"})
      expect(browser.last.status).to eq 409
      expect(browser.text).to include("the offer has changed since you looked at it")
      browser.press("/services/tasks/update")
      expect(browser.last.status).to eq 303
    end

    it "is refused in the words of the engine" do
      browser.get("/services/tasks/update")
      demo.call(:drill, service: "tasks")
      browser.press("/services/tasks/update")
      expect(browser.last.status).to eq 409
      expect(browser.text).to include("Tasks is busy already.")
    end

    it "sends the lines of its log only once" do
      run = demo.call(:drill, service: "tasks")[:run]
      clock.turn(10)
      browser.get("/runs/#{run}")
      last = browser.last.body[/data-last="(\d+)"/, 1].to_i
      clock.turn(4)
      browser.get("/runs/#{run}?after=#{last}")
      numbers = browser.last.body.scan(/id="log-(\d+)"/).flatten.map(&:to_i)
      expect(numbers).not_to be_empty
      expect(numbers).to all(be > last)
    end

    it "tells how the backup caught it" do
      browser.get("/runs/38")
      expect(browser.text).to include("Photos stayed on 1.141.0", "The backup caught it: 1.141.0 and its data are back.", "The number of photos fell from 48,212 to 0")
    end
  end

  describe "going back" do
    it "says what is lost, and wants a tick for it" do
      browser.get("/services/tasks/go_back")
      expect(browser.text).to include("You lose what was written since 1 January", "compose.yaml or .env has changed since then")
      browser.press("/services/tasks/go_back")
      expect(browser.last.status).to eq 422
      expect(demo.call(:overview)[:running]).to be_nil
      browser.press("/services/tasks/go_back", sure: "yes")
      expect(browser.last.status).to eq 303
      expect(demo.call(:overview)[:running]).to include(kind: "go_back", to: "2.9.0")
    end
  end

  it "says why a service waits" do
    {
      "wiki" => "nobody has read for you yet", "maps" => "5.0.0 lies in between: you skipped it", "music" => "On hold. On the copy, it did not answer",
      "backups" => "set up differently than at its fire drill", "calendar" => "needs to pass a fire drill first"
    }.each do |id, words|
      browser.get("/services/#{id}")
      expect(browser.text).to include(words)
    end
  end

  it "puts everything aside when Belay is halted, and says what to do" do
    demo = Belay::Web::Demo.new(scene: :halted, clock:)
    browser = Browser.new(page_for(demo))
    %w[/ /history /plugins /services/tasks].each do |path|
      browser.get(path)
      expect(browser.text).to include("Going back failed, so all updates are stopped", "Read the report", "Repair Recipes on the server", "/var/lib/belay/backups/recipes/43"), path
    end
    browser.get("/services/tasks")
    expect(browser.text).to include("Stopped, like all updates.").and not_include("Planned for")
    browser.press("/all/works_again")
    browser.follow
    expect(browser.text).to include("tomorrow at 10:30").and not_include("all updates are stopped")
  end

  it "skips, offers again, pauses and resumes with one press" do
    browser.get("/services/photos")
    browser.press("/services/photos/skip")
    browser.follow
    expect(browser.text).to include("Skipped. Belay offers the next version", "1.143.0 (you skipped it)")
    browser.press("/services/photos/unskip")
    expect(service("photos")[:status]).to eq "planned"
    browser.follow
    browser.press("/services/photos/pause")
    expect(service("photos")[:status]).to eq "paused"
    browser.get("/")
    browser.press("/all/pause_all")
    browser.follow
    expect(browser.text).to include("Everything is paused, so nothing updates by itself.")
  end

  it "says in the overview that the last look at a service with a coming update did not work" do
    overview = demo.call(:overview)
    photos = overview[:services].find { it[:id] == "photos" }
    allow(demo).to receive(:call).and_call_original
    allow(demo).to receive(:call).with(:overview).and_return(overview.merge(services: [photos.merge(error: "app runs another image than its pin says")]))
    browser.get("/")
    expect(browser.text).to include("The last look did not work. Open it to see why.", "Tuesday")
  end

  it "shows plugins, and adds one that may be added here" do
    browser.get("/plugins")
    expect(browser.text).to include("It rests until today at 21:00", "It took longer than 20 seconds.", "ntfy")
    expect(ways.grep(%r{/add})).to be_empty
    browser.get("/plugins?q=python")
    expect(ways).to include "/plugins/belay/pypi"
    expect(ways).not_to include "/plugins/belay/numbers"
    browser.get("/plugins/belay/pypi")
    browser.press("/plugins/belay/pypi/add")
    expect(browser.follow.status).to eq 200
    expect(browser.text).to include "Python packages 1.0.0 is here now."
    browser.get("/plugins/belay/forgejo")
    expect(browser.text).to include("This needs your server", "It may talk to: files.example.org", "belay plugin update forgejo")
    expect(ways.grep(%r{/add})).to be_empty
  end

  it "has no button for a new plugin that gets something from belay.yml, but the reason and the command" do
    why = "belay.yml gives settings or secrets to pypi already, and only the owner can say that they are for this one"
    allow(demo).to receive(:call).and_wrap_original do |original, action, **more|
      answer = original.call(action, **more)
      (action == :plugin) ? answer.merge(can: nil, why:, command: "belay plugin add belay/pypi") : answer
    end
    browser.get("/plugins/belay/pypi")
    expect(browser.text).to include("This needs your server", why, "belay plugin add belay/pypi")
    expect(ways.grep(%r{/add})).to be_empty
  end

  it "finds a plugin under the name that its registry gives itself, and goes on with the one of belay.yml" do
    allow(demo).to receive(:call).and_wrap_original do |original, action, **more|
      answer = original.call(action, **more)
      next answer unless action == :market
      answer.merge(registries: answer[:registries].map { (it[:name] == "team") ? it.merge(listed_as: "our-plugins") : it } + @others.to_a)
    end
    expect(browser.get("/plugins/our-plugins/issue-tracker")["location"]).to eq "/plugins/team/issue-tracker?as=our-plugins"
    expect(browser.follow.status).to eq 200
    expect(browser.text).to include "The link that led here named the registry our-plugins. That is how this one calls itself; your belay.yml calls it team."
    ["", "?as=team", "?as=somebody-else"].each { |words| expect(browser.get("/plugins/team/issue-tracker#{words}").body).not_to include "came-as" }
    expect(browser.get("/plugins/nobodys/issue-tracker").status).to eq 404
    @others = [{name: "other", listed_as: "our-plugins"}]
    expect(browser.get("/plugins/our-plugins/issue-tracker").status).to eq 404 # nobody can tell which one is meant
    @others = [{name: "our-plugins", listed_as: "x"}]
    expect(browser.get("/plugins/our-plugins/issue-tracker").status).to eq 404 # belay.yml comes first
  end

  it "leads nobody from the website of the public registry to another one that took its name" do
    allow(demo).to receive(:call).and_wrap_original do |original, action, **more|
      answer = original.call(action, **more)
      next answer unless action == :market
      answer.merge(registries: answer[:registries].reject { it[:name] == "belay" }.map { it.merge(listed_as: "belay") })
    end
    expect(browser.get("/plugins/belay/issue-tracker").status).to eq 404
  end

  it "keeps the picture of a stranger in a place where nothing can run" do
    icon = browser.get("/plugins/belay/pypi/icon.svg")
    expect([icon.status, icon["content-type"]]).to eq [200, "image/svg+xml"]
    expect(icon["content-security-policy"]).to start_with("default-src 'none'").and end_with("sandbox")
    expect(browser.get("/plugins/belay/nothing/icon.svg").status).to eq 404
  end

  it "has an answer for an address that leads nowhere" do
    ["/nope", "/services/nobody", "/services/tasks/explode", "/runs/abc", "/services/tasks/skip"].each do |path|
      expect(browser.get(path).status).to eq(404), path
      expect(browser.text).to include "There is nothing here."
    end
    expect(browser.get("/runs/999").status).to eq 409
    expect(browser.get("/services/router/update").status).to eq 409
  end

  it "says what is known about the running version, what the update closes, and that nothing goes faster" do
    browser.get("/")
    expect(browser.text).to include("Closes two security holes", "One known security hole", "Last repairs: 19 February 2027")
    browser.get("/services/tasks")
    expect(browser.text).to include("Planned for tomorrow at 10:30. 2.9.2 closes two security holes. It still waits for its day, unless you press the button.",
      "Known about 2.9.1 High risk Everybody could read a shared list 2.9.2 closes it. Told by the plugin advisories.")
    browser.get("/services/wiki")
    expect(browser.text).to include("One warning where Belay cannot tell", "Look yourself whether they are about 1.25.4")
    browser.get("/services/recipes")
    expect(browser.text).to not_include("Known about").and not_include("security hole")
  end

  it "shows what strangers wrote as text" do
    evil = "<script>alert(1)</script>"
    allow(demo).to receive(:call).and_wrap_original do |original, action, **more|
      answer = original.call(action, **more)
      next answer unless action == :service
      answer.merge(title: evil, about: evil, error: evil, link: "javascript:alert(1)", steps: [evil], next: answer[:next].merge(version: evil, later: [evil], url: "javascript:alert(1)", opinion: {decision: "go", summary: evil, changes: [evil], steps: [evil], read_at: "2027-01-10T12:00:00+01:00"}),
        notes: [{version: evil, published_at: nil, url: "javascript:alert(1)", text: evil, breaking: evil, major: true}],
        warnings: [true, false].map { {id: evil, kind: "security", severity: nil, title: evil, url: "javascript:alert(1)", published_at: nil, package: evil, fixed: [evil], on: nil, plugin: evil, sure: it, closed: it} })
    end
    ["/services/paperwork", "/services/paperwork/update"].each do |path|
      expect(browser.get(path).status).to eq 200
      expect(browser.last.body).not_to match(/<script>|href="javascript/)
    end
  end

  describe "when the engine is silent" do
    let(:silent) { Object.new.tap { |client| client.define_singleton_method(:call) { |*, **| raise Errno::ECONNREFUSED } } }
    let(:browser) { Browser.new(page_for(silent)) }

    it "says so on every page, and looks again by itself" do
      %w[/ /history /plugins /services/tasks /runs/1].each do |path|
        expect(browser.get(path).status).to eq 503
        expect(browser.text).to include("The engine does not answer.", "Your services keep running.")
        expect(browser.last.body).to include("data-live", 'data-pulse="none"')
      end
    end

    it "gives a pulse that differs from any real one" do
      expect(browser.get("/pulse").status).to eq 503
      expect(JSON.parse(browser.last.body)).to eq("pulse" => "none")
    end

    it "takes half an answer and a broken line for silence too" do
      [nil, "nonsense", EOFError, Timeout::Error, JSON::ParserError, Errno::ENOENT].each do |failure|
        client = Object.new
        client.define_singleton_method(:call) { |*, **| failure.is_a?(Class) ? raise(failure) : failure }
        expect(Browser.new(page_for(client)).get("/").status).to eq(503), failure.inspect
      end
    end
  end
end

RSpec::Matchers.define_negated_matcher :not_include, :include
