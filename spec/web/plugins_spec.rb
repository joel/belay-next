# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe "the page for plugins" do
  let(:clock) { TurnedClock.new }
  let(:demo) { Belay::Web::Demo.new(clock:) }
  let(:browser) { Browser.new(page_for(demo)) }

  # The names of the plugins that the list shows, in its order.
  def offers = browser.last.body.scan(/id="offer-[a-z]+-([a-z-]+)"/).flatten

  # Opens the page with something changed in the answer about one installed plugin.
  def with(name, **facts)
    allow(demo).to receive(:call).and_wrap_original do |original, action, **more|
      answer = original.call(action, **more)
      next answer unless action == :plugins
      answer.merge(installed: answer[:installed].map { (it[:name] == name) ? it.merge(facts) : it })
    end
    browser.get("/plugins")
  end

  describe "what is installed" do
    it "says first whether it needs the owner, and the worst comes first" do
      browser.get("/plugins")
      expect(browser.text).to include("Two plugins need you.", "Issue tracker was withdrawn and Album check did not work the last time.", "There is a newer version of Forgejo releases and Fresh backups.")
      expect(browser.text.index("It was withdrawn. It still runs here.")).to be < browser.text.index("The last time, it did not work.")
      expect(browser.text).to include("belay plugin remove issue-tracker")
    end

    it "says what a newer version wants besides, or that it wants nothing" do
      browser.get("/plugins")
      expect(browser.text).to include("Version 1.3.0 is out, and it wants more: It may talk to: files.example.org", "Version 0.5.0 is out. It may do no more than this one.")
    end

    it "says when everything is well, and what a plugin is when there is none" do
      {calm: "Both plugins are well.", empty: "No plugins yet."}.each do |scene, headline|
        browser = Browser.new(page_for(Belay::Web::Demo.new(scene:, clock:)))
        browser.get("/plugins")
        expect(browser.text).to include headline
      end
    end

    it "says that a harmful one is not started, and why" do
      with("advisories", stopped: {level: "harmful", why: "it sends names away", link: nil}, kept_out: "its registry has stopped it")
      expect(browser.text).to include("Three plugins need you.", "It does harm, so Belay does not start it any more. It sends names away.")
      expect(browser.text).not_to include "Belay does not start it. "
    end

    it "says why Belay keeps one out" do
      with("advisories", kept_out: "the files of the plugin advisories are not the ones you approved")
      expect(browser.text).to include "Belay does not start it. The files of the plugin advisories are not the ones you approved."
    end
  end

  describe "looking around" do
    it "has both registries side by side, and marks the private one and each of its plugins" do
      browser.get("/plugins")
      expect(browser.text).to include("Plugins for Belay For everybody Nine plugins.", "Our own plugins Only you see this Three plugins.", "The last try did not work: plugins.example.org did not answer in time.")
      expect(offers.size).to eq 12
      browser.get("/plugins?from=team")
      expect(offers).to eq %w[backup-age hallway-display issue-tracker]
      browser.get("/plugins/belay/pypi")
      expect(browser.text).not_to include "Only you see this"
    end

    it "finds by what a plugin does, by words, and by both" do
      {
        "does=warnings" => %w[advisories last-days], "does=versions&q=git" => %w[forgejo], "q=HALLWAY+night" => %w[hallway-display],
        "q=sends+messages" => %w[chat-room gotify hallway-display issue-tracker], "does=nonsense&from=team" => %w[backup-age hallway-display issue-tracker]
      }.each do |query, names|
        browser.get("/plugins?#{query}")
        expect(offers).to eq(names), "#{query} finds #{offers}"
      end
    end

    it "stays with the lists after they were asked for, and says that it fetches them" do
      browser.get("/plugins")
      browser.press("/plugins/look")
      expect(browser.last["location"]).to eq "/plugins#market"
      browser.get("/plugins")
      expect(browser.text).to include "Fetching…"
      clock.turn(5)
      browser.get("/plugins")
      expect(browser.text).to include "Fetch the lists now"
    end

    it "keeps what was looked for in the form, and says when nothing fits" do
      browser.get("/plugins?q=%22%3Cb%3E&does=checks")
      expect(browser.text).to include "No plugin here fits."
      expect(browser.last.body).to include('value="&quot;&lt;b&gt;"').and match(/value="checks" checked/)
    end
  end

  describe "one plugin" do
    it "says what it is told, also the names and versions of services, and where that can go" do
      browser.get("/plugins/belay/gotify")
      expect(browser.text).to include("Your Belay tells it", "Each time with the names and versions of your services, such as Tasks 2.9.1.", "It may talk to the address you write as 'server'", "Belay adds the secret token, which the plugin never sees.",
        "What it is told, it can pass on to everybody it may talk to.")
    end

    it "says why there is no button, and the command" do
      {
        "belay/chat-room" => ["because it brings an image of its own, and that can fill the disk.", "belay plugin add belay/chat-room"],
        "belay/forgejo" => ["because it wants to do more than the one that is here.", "Version 1.3.0 wants more than 1.2.0", "belay plugin update forgejo"],
        "belay/json-versions" => ["It cannot be added", "it needs the plugin contract 0.11"],
        "team/issue-tracker" => ["Withdrawn Its author has given it up.", "belay plugin remove issue-tracker"]
      }.each do |path, texts|
        browser.get("/plugins/#{path}")
        expect(browser.text).to include(*texts)
        expect(browser.last.body).not_to include "#{path}/add"
      end
    end

    it "has what belongs in belay.yml ready to copy, and says after adding that it is still to be written" do
      browser.get("/plugins/belay/gotify")
      expect(browser.text).to include("What belongs in belay.yml", "secrets: { token: /etc/belay/secrets/gotify-token }")
      browser.press("/plugins/belay/gotify/add")
      browser.follow
      expect(browser.text).to include("Gotify 1.1.0 is here now. One thing is left: belay.yml has to name it, as below.", "Write this into belay.yml")
    end

    it "is updated in its place" do
      browser.get("/plugins/team/backup-age")
      expect(browser.text).to include("Update it to 0.5.0?", "It may do no more than 0.4.1")
      browser.press("/plugins/team/backup-age/add")
      browser.follow
      expect(browser.text).to include "Fresh backups 0.5.0 is here now. belay.yml names it already, so there is nothing left to do."
      expect(demo.call(:plugins)[:installed].count { it[:name] == "backup-age" }).to eq 1
    end

    it "says that nothing was added when it fails, and why, and keeps the button" do
      browser.get("/plugins/team/hallway-display")
      browser.press("/plugins/team/hallway-display/add")
      expect(browser.last.status).to eq 409
      expect(browser.text).to include "Nothing was added. plugins.example.org did not answer in time."
      expect(browser.last.body).to include("/plugins/team/hallway-display/add", 'name="back" value="/plugins/team/hallway-display"')
      expect(browser.last.body).not_to include "aria-current"
      expect(demo.call(:plugins)[:installed].map { it[:name] }).not_to include "hallway-display"
    end
  end

  it "has only icons that a registry would take" do
    icons = demo.call(:market)[:plugins].filter_map { it[:icon] }
    expect(icons.size).to eq 11
    expect(icons).to all(satisfy { Belay::Plugins::Registries::Icon.new(it).harmless? })
  end
end
