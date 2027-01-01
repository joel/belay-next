# frozen_string_literal: true

require "cgi"
require "spec_helper"
require "tmpdir"

RSpec.describe Belay::Plugins::Registries::Site do
  let(:to) { Dir.mktmpdir }
  let(:list) { Showroom.list }

  after { FileUtils.rm_rf(to) }

  def build(list = self.list, to: self.to) = described_class::Build.new(list, to:).call

  def page(name) = File.read(File.join(to, name))

  # {name => bytes} of everything in a folder
  def files(folder) = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).select { File.file?(File.join(folder, it)) }.to_h { [it, File.binread(File.join(folder, it))] }

  def words(html) = CGI.unescapeHTML(html.gsub(/<[^>]*>/, " ")).squeeze(" ")

  def entry(name = "gotify", **changes) = {**Showroom.plugin(name), **changes.transform_keys(&:to_s)}

  # A plugin with one version, whose plugin.yml was changed.
  def changed(name = "gotify", **changes)
    plugin = entry(name)
    manifest = Psych.safe_load(plugin["versions"].first["manifest"]).merge(changes.transform_keys(&:to_s))
    {**plugin, "versions" => [{**plugin["versions"].first, "version" => manifest["version"], "manifest" => Psych.dump(manifest)}]}
  end

  describe "a website" do
    it "has a page for every plugin and leaves nothing out" do
      expect(build).to be_empty
      expect(list["plugins"].size).to eq 12
      list["plugins"].each { |plugin| expect(page("plugins/#{plugin["name"]}.html")).to include("belay plugin add belay/#{plugin["name"]}") }
    end

    it "is made of the same bytes when the list is the same" do
      Dir.mktmpdir do |other|
        build
        build(Showroom.list, to: other)
        expect(files(to)).to eq files(other)
      end
    end

    it "leads somewhere with every link, also to a place on a page" do
      build
      pages = files(to).select { |name, _| name.end_with?(".html") && name != "404.html" }.transform_values { it.dup.force_encoding("UTF-8") }
      lost = pages.flat_map do |name, html|
        html.scan(/\s(?:href|src)="([^"]*)"/).flatten.reject { it.start_with?("https://") }.reject do |link|
          path, anchor = CGI.unescapeHTML(link).split("#", 2)
          target = path.empty? ? name : File.expand_path(path.sub(/\?.*/, ""), "/#{File.dirname(name)}").delete_prefix("/")
          File.file?(File.join(to, target)) && (anchor.nil? || pages.fetch(target).include?(%( id="#{anchor}")))
        end.map { "#{name}: #{it}" }
      end
      expect(lost).to be_empty
    end

    it "uses each id once on a page, and has one headline" do
      build
      files(to).select { |name, _| name.end_with?(".html") }.each do |name, html|
        expect(html.scan(/\sid="([^"]+)"/).flatten.tally.select { |_, times| times > 1 }).to be_empty, name
        expect(html.scan("<h1").size).to eq(1), name
      end
    end

    it "loads nothing from elsewhere" do
      build
      files(to).select { |name, _| name.end_with?(".html") }.each do |name, html|
        loaded = html.scan(/<(?:img|script|link rel="(?:stylesheet|preload|icon|apple-touch-icon)")[^>]*?(?:src|href)="([^"]+)"/).flatten
        expect(loaded.grep(%r{\A(?:https?:)?//}).reject { it.start_with?(list["homepage"]) }).to be_empty, name
        expect(html).to include("default-src 'none'").and include("form-action 'none'")
      end
      expect(page("assets/showroom.css")).not_to match(%r{url\(["']?(?:https?:)?//|@import})
    end

    it "takes the page of a plugin away when the plugin is gone, and touches nothing else" do
      build
      File.write(File.join(to, "index.json"), "{}")
      build({**list, "plugins" => [entry]})
      expect(Dir.children(File.join(to, "plugins"))).to eq ["gotify.html"]
      expect(page("index.json")).to eq "{}"
    end

    it "does not write over a file that it has not made" do
      File.write(File.join(to, "index.html"), "mine")
      expect { build }.to raise_error(Belay::Refuse, /index.html is already in/)
      expect(files(to)).to eq("index.html" => "mine")
    end

    it "never deletes outside of its folder, whatever its record says" do
      Dir.mktmpdir do |home|
        File.write(File.join(home, "precious"), "")
        FileUtils.mkdir_p(File.join(home, "site"))
        File.write(File.join(home, "site", ".belay-site"), "../precious\n#{home}/precious\n")
        build(to: File.join(home, "site"))
        expect(File).to exist(File.join(home, "precious"))
      end
    end
  end

  describe "the website of a private registry" do
    before { build({**list, "name" => "home", "title" => "Plugins of the house", "about" => "Only for us.", "homepage" => nil, "plugins" => [entry, entry("npm")]}) }

    it "carries its own name everywhere" do
      expect(words(page("index.html"))).to include("Plugins of the house", "Only for us.")
      expect(files(to).values.join.b).not_to include("Belay plugins", "plugins.example.org", "add belay/")
      expect(page("plugins/npm.html")).to include("belay plugin add home/npm", 'data-path="/plugins/home/npm"')
    end

    it "says in belay.yml which registry a block is meant for" do
      expect(words(page("plugins/gotify.html"))).to include("plugins:\n gotify:\n from: home\n settings:")
      expect(words(page("plugins/npm.html"))).to include("plugins:\n npm:\n from: home\nservices:")
    end
  end

  describe "the page of a plugin" do
    it "says what it does, where it may reach, what it wants, who made it and how it was reviewed" do
      build
      said = words(page("plugins/prometheus.html"))
      expect(said).to include("Checks that a service really works", "an address that you write the address of Prometheus", "login (optional)", "Quiet Harbour", "Read by a person", "Belay 1.0 or newer")
    end

    it "says that the lines are only for more when it works without them" do
      lines = ->(**changes) do
        build({**list, "plugins" => [changed(**changes)]})
        words(page("plugins/gotify.html"))
      end
      optional = {"server" => {"type" => "url", "about" => "the server", "default" => "https://gotify.example.org"}}
      expect(lines.call(settings: optional, secrets: {"token" => {"about" => "a token", "optional" => true}})).to include("If you want more, write this into belay.yml", "It works without these lines.")
      expect(lines.call(settings: optional)).not_to include("It works without these lines.")
      filled = {"repo" => {"per" => "service", "from" => "github", "about" => "owner/name"}}
      said = lines.call(contract: "0.10", answers: ["event", "warnings"], settings: filled, secrets: {"token" => {"about" => "a token", "optional" => true}}, hosts: ["api.example.org"])
      expect(said).to include("without these lines for every service of which Belay knows the repository on GitHub.")
    end

    it "says what a version may do more than the one before, and when that is nothing" do
      build
      said = words(page("plugins/prometheus.html"))
      expect(said).to match(/0\.2\.0 .* It may do more than 0\.1\.1 Its secrets: login .* 0\.1\.1 .* It may do exactly what 0\.1\.0 could/m)
      expect(said).not_to include("Its secrets: none")
      expect(words(page("plugins/grafana.html"))).to match(/It no longer has It hears of, and may pass on: update.started/)
    end

    it "calls an address of the owner so in our words, whatever its author says about it" do
      ["(x)", "nobody", "api.example.org", ","].each do |about|
        build({**list, "plugins" => [changed(settings: {"server" => {"type" => "url", "about" => about}})]})
        expect(page("plugins/gotify.html")).to include("<strong>an address that you write</strong>"), about
        expect(page("plugins/gotify.html")).not_to include("<strong>#{about}"), about
        check = changed("prometheus", settings: {"server" => {"type" => "url", "about" => about}})
        build({**list, "plugins" => [check]})
        expect(words(page("index.html"))).to include("It asks an address that you write (#{about}) and the service itself"), about
      end
    end

    it "shows the worst reason to stop a version, in whatever order they stand" do
      stops = [{"versions" => ["0.1.0"], "level" => "withdrawn", "why" => "Mild."}, {"versions" => "all", "level" => "harmful", "why" => "Bad."}].map { {"name" => "gotify", **it} }
      [stops, stops.reverse].each do |stopped|
        build({**list, "stopped" => stopped})
        expect(words(page("plugins/gotify.html"))).to include("Harmful. Do not use it Bad.")
      end
    end

    it "shows all versions as stopped when nobody can read which ones are meant" do
      build({**list, "stopped" => [{"name" => "gotify", "versions" => ["0.1"], "level" => "harmful", "why" => "It sent the token away."}]})
      expect(words(page("plugins/gotify.html"))).to include("Harmful. Do not use it", "It sent the token away.")
    end

    it "offers the newest version that nobody has stopped" do
      build({**list, "stopped" => [{"name" => "json-versions", "versions" => ["0.2.1"], "level" => "withdrawn", "why" => "It counted wrong."}]})
      expect(words(page("plugins/json-versions.html"))).to include("belay plugin add", "Withdrawn: It counted wrong.")
    end

    it "offers no way in when all versions are stopped, and says why" do
      build({**list, "stopped" => [{"name" => "gotify", "versions" => "all", "level" => "harmful", "why" => "It sent the token away.", "link" => "https://example.org/why"}]})
      said = page("plugins/gotify.html")
      expect(words(said)).to include("Harmful. Do not use it", "It sent the token away.")
      expect(said).not_to match(/belay plugin add|data-path/)
      expect(words(page("index.html"))).to include("Out of use. It sent the token away.")
    end

    it "shows a plugin for a newer Belay with that reason and no way in" do
      build({**list, "plugins" => [entry("npm"), changed(contract: "7.0")]})
      expect(words(page("plugins/gotify.html"))).to include("needs the contract 7.0")
      expect(page("plugins/gotify.html")).not_to include("belay plugin add")
      expect(words(page("index.html"))).to include("Needs another Belay")
    end
  end

  describe "what the browser filters" do
    it "stands on every plugin in every room, in small letters and without accents" do
      build({**list, "plugins" => [entry("home-assistant"), changed(title: "Übersicht & Größe")]})
      found = page("index.html").scan(/data-name="([^"]+)" data-words="([^"]+)"/)
      expect(found.map(&:first)).to eq %w[home-assistant home-assistant gotify]
      expect(CGI.unescapeHTML(found.last.last)).to start_with("ubersicht & große gotify sends what belay did").and include("an address that you write the address of gotify", "sends messages")
    end

    it "puts a plugin into the room of everything it does" do
      build
      rooms = page("index.html").scan(%r{<section class="room" id="(\w+)".*?</section>}m).flatten
      expect(rooms).to eq %w[versions warnings checks messages]
      names = ->(room) { page("index.html")[%r{<section class="room" id="#{room}".*?</section>}m].scan(/data-name="([^"]+)"/).flatten }
      expect(names["warnings"]).to eq %w[end-of-life github-advisories]
      expect(names["versions"]).to include("json-versions", "home-assistant")
      expect(names["messages"]).to include("home-assistant")
    end
  end

  describe "text from strangers" do
    attack = %("><script>alert(1)</script><img src=x onerror=alert(1)><a href="javascript:alert(1)">x</a>)

    it "never becomes an element, wherever it stands" do
      plugin = changed(title: attack[0, 60], about: attack, licence: attack[0, 60], settings: {"server" => {"type" => "url", "about" => attack}},
        secrets: {"token" => {"about" => attack}})
      plugin = {**plugin, "readme" => "# #{attack}\n\n#{attack}\n\n| #{attack} |\n| --- |\n| #{attack} |", "publisher" => {"name" => attack, "url" => "javascript:alert(1)"}, "source" => "javascript:alert(1)"}
      build({**list, "title" => attack[0, 60], "about" => attack, "serial" => attack, "plugins" => [plugin],
        "stopped" => [{"name" => "gotify", "versions" => "all", "level" => attack, "why" => attack, "link" => "javascript:alert(1)", "since" => attack}]})
      files(to).select { |name, _| name.end_with?(".html") }.each do |name, html|
        expect(html.scan(/<script[^>]*>/)).to match([a_string_matching(/\A<script>\z/), a_string_matching(/src="[^"]*assets\/showroom\.js/)]), name
        attributes = html.scan(/<[a-z][a-z0-9]*((?:\s+[a-zA-Z-]+(?:="[^"]*")?)*)\s*>/).flatten.flat_map { it.scan(/\s([a-zA-Z-]+)(?:="([^"]*)")?/) }
        expect(attributes.map(&:first).grep(/\A(?:on|style\z|srcdoc\z)/i)).to be_empty, name
        expect(attributes.select { |key, value| %w[href src].include?(key) && value.match?(/\A\s*(?:javascript|data):/i) }).to be_empty, name
        expect(html.scan(/<img [^>]*src="([^"]*)"/).flatten.uniq).to all(match(%r{\A(?:\.\./|https://plugins\.example\.org/)?(?:icons/gotify\.svg|assets/no-icon\.svg)\z})), name
      end
    end

    it "loses hidden letters that could turn a sentence around" do
      build({**list, "plugins" => [entry(publisher: {"name" => "Good\u202Elive", "url" => nil}, readme: "see\u202E\u0007 this")]})
      expect(page("plugins/gotify.html")).not_to match(/[\u202E\u0007]/)
    end

    it "never leads out of the folder with a name" do
      names = ["../../evil", "a/b", "", "UPPER", "x\n", ".", "index.html", nil, 7]
      said = build({**list, "plugins" => [entry, *names.map { entry(name: it) }]})
      expect(said.size).to eq names.size
      expect(Dir.children(File.join(to, "plugins"))).to eq ["gotify.html"]
      expect { build({**list, "name" => "../home"}) }.to raise_error(Belay::Refuse)
    end

    it "does not hide the other plugins when one entry is nonsense" do
      nonsense = [nil, 7, [], {}, {"name" => "aaa"}, {"name" => "bbb", "versions" => 3}, {"name" => "ccc", "versions" => [nil]}]
      odd = entry("npm", name: "ddd", publisher: 3, icon: 4, readme: ["x"], source: 5, versions: [{"version" => nil, "manifest" => 9, "review" => {}, "added" => []}])
      expect(build({**list, "plugins" => [*nonsense, odd, entry], "stopped" => [nil, 3, {"name" => "gotify", "versions" => nil}]}).size).to eq(nonsense.size + 1)
      expect(page("index.html")).to include("plugins/gotify.html", "plugins/ddd.html")
    end

    it "is not believed when it names a review that does not exist" do
      plugin = entry
      plugin["versions"].first["review"] = "certified"
      build({**list, "plugins" => [plugin]})
      expect(words(page("plugins/gotify.html"))).to include("How it was reviewed Checked by a machine")
    end
  end

  describe "an icon from a stranger" do
    def svg(inside, more = "") = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"#{more}>#{inside}</svg>)
    def harmless?(text) = Belay::Plugins::Registries::Icon.new(text).harmless?

    it "is used when it holds plain shapes" do
      Showroom.list["plugins"].filter_map { it["icon"] }.each { |icon| expect(harmless?(icon)).to be(true), icon }
      expect(harmless?(%(<?xml version="1.0" encoding="UTF-8"?>\n<!-- by me -->\n#{svg("<title>A - b</title><defs><linearGradient id='g'><stop offset='0'/></linearGradient></defs><g fill='url(#g)'><path d='M0 0h9'/></g>")}\n))).to be true
    end

    it "is refused when it holds anything else" do
      [
        svg("<script>alert(1)</script>"), svg("<path d='M0 0' onclick='alert(1)'/>"), svg("", " onload='alert(1)'"), svg("<a href='javascript:alert(1)'><path/></a>"),
        svg("<image href='https://example.org/x.png'/>"), svg("<use href='#x'/>"), svg("<foreignObject><p>x</p></foreignObject>"), svg("<style>*{}</style>"),
        svg("<path style='fill:red'/>"), svg("<path fill='url(https://example.org/x)'/>"), svg("<path fill='URL(//example.org)'/>"), svg("<path fill='u&#114;l(x)'/>"),
        svg("<animate attributeName='href' values='x'/>"), svg("<svg:script>x</svg:script>"), svg("<path/>", " xmlns:x='http://www.w3.org/1999/xlink'"),
        svg("<![CDATA[<script>]]>"), svg("<g>"), svg("</g>"), svg("<path d=M0/>"), "#{svg("")}<script/>", "#{svg("")}#{svg("")}", "<svg viewBox='0 0 1 1'/>",
        "<!DOCTYPE svg [<!ENTITY x 'y'>]>#{svg("")}", "<?xml-stylesheet href='x.css'?>#{svg("")}", "<html></html>", "text", "", nil, 7, svg("\xFF"), svg(" " * 17_000)
      ].each { |icon| expect(harmless?(icon)).to be(false), icon.inspect[0, 200] }
    end

    it "is answered quickly when it was written to keep us busy" do
      ["<g " * 5000, "<path #{"a='b' " * 2500}", "<!--#{"-" * 16_000}", "<g>" * 5000, "<path #{"a=" * 7000}", " " * 16_000].each do |inside|
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        harmless?(svg(inside)[0, 16 * 1024])
        expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1, inside[0, 12]
      end
    end

    it "is replaced by ours when it is refused, and the keeper hears of it" do
      expect(build({**list, "plugins" => [entry(icon: svg("<script>alert(1)</script>"))]})).to eq ["the icon of gotify is not used: it holds more than plain shapes"]
      expect(page("index.html")).to include("assets/no-icon.svg")
      expect(File).not_to exist(File.join(to, "icons"))
    end
  end
end
