# frozen_string_literal: true

# Somebody writes a plugin from docs/plugins alone, so what stands there has to be true.
RSpec.describe "docs/plugins" do
  pages = Dir[File.join(Belay::ROOT, "docs/plugins/*.md")].to_h { [File.basename(it, ".md"), File.read(it)] }
  contract = Belay::Plugins::Contract

  # [[language, text, the comment before the block]]
  define_method(:blocks) do |page|
    pages.fetch(page).scan(/(?:<!-- file: (\S+) -->\n)?^```(\w*)\n(.*?)^```$/m).map { |file, language, text| [language, text, file] }
  end

  it "lead somewhere with every link" do
    broken = pages.flat_map do |name, text|
      text.scan(/\]\((?!https?:)([^)#]*)(?:#([^)]+))?\)/).reject do |path, anchor|
        target = path.empty? ? File.join(Belay::ROOT, "docs/plugins", "#{name}.md") : File.expand_path(path, File.join(Belay::ROOT, "docs/plugins"))
        File.exist?(target) && (anchor.nil? || File.read(target).scan(/^#+ (.+)$/).flatten.map { it.downcase.delete("^a-z0-9 -").tr(" ", "-") }.include?(anchor))
      end.map { "#{name}: #{it.join("#")}" }
    end
    expect(broken).to be_empty
  end

  it "close every block of code" do
    pages.each_value { |text| expect(text.scan("```").size).to eq(text.scan(/^```\w*$/).size).and be_even }
  end

  describe "the plugin of ten minutes" do
    files = pages["README"].scan(/<!-- file: (\S+) -->\n^```\w*\n(.*?)^```$/m).to_h
    template = Dir[File.join(Belay::ROOT, "plugins/_template/common/*")].to_h { [File.basename(it), File.read(it)] }

    define_method(:tested) do |sandbox, **changed|
      Belay::Plugins::Kit::Conformance.new(plugin(files: template.merge(files, changed.transform_keys(&:to_s))), sandbox:).call
    end

    it "passes its tests" do
      checks = tested(PluginHelpers::LocalSandbox.new)
      expect(checks.reject { it.state == :ok }).to be_empty
      expect(pages["README"]).to include("All #{checks.size} checks passed")
    end

    it "passes them in shell as well", :docker do
      checks = tested(DockerSandbox.new, "plugin.yml": files["plugin.yml"].sub("ruby, /plugin/plugin.rb", "sh, /plugin/plugin.sh"))
      expect(checks.reject { it.state == :ok }).to be_empty
    end
  end

  it "has a plugin for events that passes its tests" do
    files = pages["events"].scan(/<!-- file: (\S+) -->\n^```\w*\n(.*?)^```$/m).to_h
    template = Dir[File.join(Belay::ROOT, "plugins/_template/common/*")].to_h { [File.basename(it), File.read(it)] }
    checks = Belay::Plugins::Kit::Conformance.new(plugin(files: template.merge(files)), sandbox: PluginHelpers::LocalSandbox.new).call
    expect(checks.reject { it.state == :ok }.map { [it.name, it.advice] }).to be_empty
  end

  it "says of each range in the table of the contract what Belay says" do
    rows = pages["contract"][/^\| Text \| Why \|\n.*?\n\n/m].lines.drop(2)
    texts = rows.flat_map { it.split(/(?<!\\)\|/)[1].to_s.scan(/`"(.+?)"`/).flatten }.map { it.gsub("\\|", "|") }
    expect(texts.size).to be > 15
    expect(texts.select { Belay::Domain::VersionRange.new(it).readable? }).to be_empty
  end

  describe "the contract" do
    it "shows only what Belay says and understands" do
      ask = nil
      kinds = blocks("contract").select { |language, *| language == "json" }.flat_map { |_, text, _| text.lines }.map do |line|
        said = JSON.parse(line)
        if (ask = said["ask"] || ask) && said["ask"]
          real = contract.question(ask, settings: said["settings"], secrets: said["secrets"], service: (service if said["service"]), event: (event if said["event"]), moment: said["moment"])
          expect(said).to match(real.merge("service" => an_instance_of(Hash), "event" => an_instance_of(Hash)).slice(*real.keys))
          expect(said.fetch("service", said["event"]).keys).to eq real.fetch("service", real["event"]).keys
          "ask #{ask}"
        elsif said["status"]
          expect(said.keys).to eq %w[status url headers body]
          "reply"
        elsif said.dig("error", "code")
          expect(said["error"].keys).to eq %w[code message]
          "refusal"
        else
          kind, inside = contract.message(line)
          expect(contract.strangers(ask, kind, inside)).to be_empty
          {"fetch" => -> { contract.request(inside) }, "answer" => -> { contract.answer(ask, inside) }, "error" => -> { contract.error(inside) }}.fetch(kind).call
          (kind == "answer") ? "answer #{ask}" : kind
        end
      end
      expect(kinds.uniq).to include(*contract::QUESTIONS.flat_map { ["ask #{it}", "answer #{it}"] }, "reply", "refusal", "fetch", "error")
    end

    it "names the fixed values of the test kit" do
      fixed = Belay::Plugins::Kit::Example
      expect(pages["contract"]).to include("`#{fixed::ID}`", "`#{fixed::TIME.iso8601}`", "`data.run` is `#{fixed::RUN}`")
    end

    it "names every event, and no other" do
      listed = pages["contract"].scan(/^\| `([a-z]+\.[a-z_]+)` \| ([^|]+) \| [^|]+ \|$/).to_h
      expect(listed).to eq Belay::Domain::Event::TYPES
    end

    it "says the same about the data of each event in both places" do
      table = ->(page) { pages[page][/^\| `type` \| when \|.*?\n\n/m] || pages[page][/^\| `type` \| when \|.*/m] }
      expect(table.call("events").strip).to eq table.call("contract").strip
      expect(EventData.documented.keys).to eq Belay::Domain::Event::TYPES.keys
    end

    it "has the real limits and the real version" do
      seconds = contract::SECONDS
      expect(pages["contract"]).to include("version **#{Belay::ReleaseInfo::CONTRACT}**", "| #{contract::FETCHES}, redirects included |", "| #{contract::REPLY / 1024 / 1024} MB |", "| #{contract::LINE / 1024 / 1024} MB |",
        "| #{contract::LOG / 1024} KB |", "| versions in one answer | #{contract::VERSIONS} |", "| #{contract::NOTES} characters |", "| #{contract::WHY} characters |", "| `numbers` | #{contract::NUMBERS} |", "| #{contract::WARNINGS}, with #{contract::RANGES} ranges each |", "| #{contract::WARNED / 1024} KB |", "| #{contract::TITLE} characters |", "less than #{Belay::Domain::Warning::SOON} days", "| #{Belay::Plugins::Wire::SECONDS} seconds |",
        "#{seconds["versions"]} seconds for `versions`, #{seconds["running"]} for `running`, #{seconds["check"]} for `check`, #{seconds["event"]} for `event`")
    end

    it "names every field" do
      contract::FIELDS.each_value { |fields| fields.each { expect(pages["contract"]).to include("`#{it}`") } }
    end
  end

  it "show a manifest that is valid, and explain everything in it" do
    shown = blocks("manifest").map { it[1] }.select { it.start_with?("contract:") }
    expect(shown).not_to be_empty
    shown.each { |text| expect { Belay::Plugins::Manifest.parse(text) }.not_to raise_error }
    Belay::Plugins::ManifestReader::KEYS.each { expect(pages["manifest"]).to match(/`#{it}`/) }
    %w[from for].each { expect(pages["manifest"]).to include("| `#{it}` |") }
    Belay::Plugins::Setting::TYPES.each { expect(pages["manifest"]).to include("`#{it}`") }
  end

  it "show examples that can be read" do
    shown = blocks("testing").map { it[1] }.select { it.match?(/^ask:/) }
    expect(shown.size).to eq 2
    folder = plugin(files: {"examples/releases.json" => "[]", **shown.each_with_index.to_h { |text, i| ["examples/#{i}.yml", text] }})
    Belay::Plugins::Kit::Example.files(folder).each { |path| expect { Belay::Plugins::Kit::Example.read(path) }.not_to raise_error }
    (Belay::Plugins::Kit::ExampleReader::KEYS + Belay::Plugins::Kit::ExampleReader::REQUEST).each { expect(pages["testing"]).to include("`#{it}`") }
  end

  it "show how the container is really started" do
    shown = blocks("security").first[1].gsub("\\\n", " ").split
    expect(shown).to include(*Belay::Plugins::Sandbox::LIMITS)
    expect(shown.grep(/\A--(privileged|volume|cap-add|device|publish)/)).to be_empty
  end
end
