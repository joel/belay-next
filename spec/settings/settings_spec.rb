# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Settings do
  it "fills in what the owner left out" do
    settings = parse(file)
    expect(settings).to have_attributes(box: "this server", state: "/var/lib/belay", backups: "/var/lib/belay/backups",
      socket: "/var/lib/belay/run/engine.sock", helper_image: "curlimages/curl:8.16.0@sha256:463eaf6072688fe96ac64fa623fe73e1dbe25d8ad6c34404a669ad3ce1f104b6", check_every: 21_600, plugins: {}, github_token_file: nil)
    expect(settings.reader.enabled).to be false
    expect(settings.services["photos"]).to have_attributes(id: "photos", title: "photos", mode: :manual, wait: 259_200, majors: :auto, keep: 3,
      folder: "/srv/apps/photos", updates: ["web"], companions: [], data: [], ready_seconds: 600, stable_seconds: 60, running: nil)
  end

  it "cannot be changed afterwards" do
    settings = parse(file(entry("commands" => {"migrate" => ["app", "migrate"]})))
    expect(Ractor.shareable?(settings)).to be true
    expect { settings.services["photos"].commands["migrate"] << "x" }.to raise_error FrozenError
  end

  it "tells everything that is wrong in one go" do
    told = problems(file(entry("data" => nil, "mode" => "yolo", "update" => [], "colour" => "red")))
    expect(told).to contain_exactly(
      "photos: colour is not a setting", "photos: mode must be auto, manual or watch, not 'yolo'",
      /\Aphotos: update is missing: list the compose services/, /\Aphotos: no backup, no update: .* write data: none\z/
    )
  end

  it "counts one problem as one" do
    expect { parse(file(nope: 1)) }.to raise_error Belay::Fail, "belay.yml has 1 problem:\n- nope is not a setting"
  end

  it "does not accept an unknown name anywhere, and guesses what was meant" do
    told = problems(file(entry("moed" => "auto", "check" => {"url" => "http://127.0.0.1/", "contain" => "ok"}, "counts" => [{"in" => "db", "run" => ["count"], "wat" => "rows"}]),
      schedule: {"wait_day" => 2}, reader: {"comand" => "claude"}, plugins: {"ntfy" => {"secret" => {}}}, bakups: "/srv"))
    expect(told).to contain_exactly(
      "photos: moed is not a setting. Did you mean mode?", "photos: check.contain is not a setting. Did you mean contains?",
      "photos: counts, entry 1: wat is not a setting. Did you mean what?", "schedule.wait_day is not a setting. Did you mean wait_days?",
      "reader.comand is not a setting. Did you mean command?", "plugins.ntfy.secret is not a setting. Did you mean secrets?",
      "bakups is not a setting. Did you mean backups?"
    )
  end

  it "says so when the file cannot be read" do
    Dir.mktmpdir do |folder|
      expect { described_class.load("#{folder}/belay.yml") }.to raise_error Belay::Fail, "cannot read #{folder}/belay.yml: No such file or directory"
      File.write("#{folder}/belay.yml", "box: Zuhause ☂")
      expect(described_class.load("#{folder}/belay.yml").box).to eq "Zuhause ☂"
    end
  end

  # What must be true of every file that is accepted, however odd it looks.
  def expect_safe(settings)
    settings.services.each_value do |service|
      if service.watch?
        expect([service.image, service.github, service.versions.keys.first].compact).not_to be_empty
      else
        expect(service.folder).to start_with "/"
        expect(service.updates).not_to be_empty
        expect(service.check.url || service.check.log_fail).to be_truthy
      end
      probe = service.running
      expect([probe.container, probe.url, probe.command.first, probe.plugin.keys.first].compact.size).to eq 1 if probe
      expect(service.counts.map(&:service) + service.counts.map { it.command.first } + service.commands.values.map(&:first)).to all(be_a(String))
    end
    expect(settings.messengers.values.flat_map { it.settings.values }).to all(be_a(String))
    expect((settings.messengers.values + settings.plugins.values).flat_map { it.secrets.values }.map(&:file)).to all(start_with("/"))
  end

  # Whatever somebody writes, the answer is a sentence and not an error of Ruby, or settings that are safe.
  it "has an answer for every kind of nonsense in every place" do
    nonsense = [nil, 1, -1, 2.5, true, "", "x", "{v}{v}", "(", [], [nil], [[]], [{}], {}, {"x" => nil}, {"x" => "x"}, {"x" => []}, {"url" => 1}, {"url" => ""}, {"log_fail" => ""},
      {"container" => ""}, {"command" => []}, {"plugin" => {}}, {"file" => "", "json" => []}, {"chat" => "", "token_path" => ["a"]}, {"chat" => "1", "token_path" => ["a"]}, [{"in" => "", "run" => []}]]
    everywhere = nonsense.flat_map do |value|
      Belay::Settings::Reading::KNOWN.map { file.merge(it => value) } +
        %w[time days quiet wait_days check_hours].map { file(schedule: {it => value}) } +
        %w[telegram ntfy webhook].map { file(notify: {it => value}) } + %w[token token_file token_json].map { file(notify: {"ntfy" => {it => value}}) } +
        [file(agent: value), file(plugins: {"x" => {"secrets" => {"y" => value}}})] +
        (Belay::Settings::ServiceEntry::KNOWN + %w[current npm channel]).flat_map { |key| [file(entry(key => value)), file(entry(key => value, "mode" => "watch"))] } +
        %w[url host status contains log_fail plugins].map { file(entry("check" => {it => value})) } +
        %w[container run url command plugin match].map { file(entry("running" => {it => value})) } +
        %w[in run what].map { file(entry("counts" => [{it => value}])) }
    end
    everywhere.each do |content|
      expect_safe(parse(content))
    rescue Belay::Fail => e
      expect(e.message).to start_with "belay.yml "
    end
  end

  describe "the schedule" do
    def schedule(**settings) = parse(file(schedule: settings.transform_keys(&:to_s))).schedule

    it "understands a time without quotes" do
      found = parse("schedule: {time: 10:30, quiet: [02:00-06:00], days: [Sunday]}").schedule
      noon = DomainHelpers::NOON
      expect(found.next_slot(noon)).to eq Time.new(2027, 1, 17, 10, 30)
      expect(found.quiet?(Time.new(2027, 1, 10, 5, 59))).to be true
    end

    it "starts on the days that the owner named" do
      expect(schedule(days: %w[mon]).next_slot(DomainHelpers::NOON).wday).to eq 1
    end

    it "gives its waiting time to every service that has none of its own" do
      settings = parse("schedule: {wait_days: 0.5}\nservices: {a: {mode: watch, running: {container: a}, image: a}, b: {mode: watch, running: {container: b}, image: b, wait_days: 0}}")
      expect(settings.services.values.map(&:wait)).to eq [43_200, 0]
    end

    it "refuses a plan that could never work" do
      {
        {"time" => "25:00"} => /schedule.time: '25:00' is not a time/, {"days" => []} => /schedule.days is empty/,
        {"time" => "04:00", "quiet" => ["03:00-07:00"]} => /schedule.time: .* inside the quiet hours/,
        {"days" => ["someday"]} => /'someday' is not a day/, {"days" => ["mon-fri"]} => /'mon-fri' is not a day; choose from mon, tue/, {"quiet" => ["02:00"]} => /must be two times/,
        {"quiet" => ["02:00-02:00"]} => /does nothing/, {"quiet" => "02:00-06:00"} => /write quiet: \["02:00-06:00"\]/,
        {"check_hours" => 0} => /check_hours must be a number of 0.1 or more/, {"wait_days" => "three"} => /wait_days must be a number/
      }.each { |settings, sentence| expect(problems(file(schedule: settings))).to contain_exactly(sentence) }
    end
  end

  it "asks for full paths, and for a socket that the system can open" do
    expect(problems(file(state: "belay"))).to contain_exactly(/state must be a full path that starts with \//)
    expect(problems(file(state: "/srv/#{"long/" * 20}"))).to contain_exactly(/socket is a path of 1\d\d characters/)
  end

  describe "the reader" do
    def reader(settings) = parse(file(reader: settings)).reader

    it "reads as soon as it is there, unless it is switched off" do
      expect(reader({"command" => "/usr/local/bin/claude"}))
        .to have_attributes(enabled: true, command: "/usr/local/bin/claude", model: "sonnet", max_usd: 1, timeout: 900, env_file: nil)
      expect(reader({"command" => "claude", "enabled" => "no"}).enabled).to be false
      expect(reader({"enabled" => true}).command).to eq "claude"
    end
  end

  describe "messages" do
    def messengers(ways) = parse(file(notify: ways)).messengers

    it "go out by the ways that are part of the engine" do
      found = messengers(
        "telegram" => {"chat" => 123456, "token" => {"file" => "/srv/chat/settings.json", "json" => %w[bot token]}},
        "ntfy" => {"url" => "https://ntfy.example.org/house", "token" => "/etc/belay/ntfy"}, "webhook" => {"url" => "https://example.org/hook"}
      )
      expect(found["telegram"]).to have_attributes(settings: {"chat" => "123456"},
        secrets: {"token" => Belay::Settings::Secret.new(file: "/srv/chat/settings.json", json: %w[bot token])})
      expect(found["ntfy"]).to have_attributes(settings: {"url" => "https://ntfy.example.org/house"},
        secrets: {"token" => Belay::Settings::Secret.new(file: "/etc/belay/ntfy")})
      expect(found["webhook"]).to have_attributes(settings: {"url" => "https://example.org/hook"}, secrets: {})
    end

    it "still understand how the first generation wrote a token" do
      new = messengers("telegram" => {"chat" => "1", "token" => {"file" => "/srv/a.json", "json" => %w[bot token]}}, "ntfy" => {"url" => "https://example.org/", "token" => "/etc/a"})
      old = messengers("telegram" => {"chat" => "1", "token_json" => "/srv/a.json", "token_path" => %w[bot token]}, "ntfy" => {"url" => "https://example.org/", "token_file" => "/etc/a"})
      expect(old).to eq new
    end

    it "say what is missing, and never repeat a token" do
      {
        {"telegram" => {"token" => "/etc/a"}} => /notify.telegram.chat is missing/, {"telegram" => {"chat" => "1"}} => /notify.telegram.token is missing/,
        {"telegram" => {"chat" => "1", "token" => "hunter2"}} => %r{write token: /etc/belay/secrets/telegram-token}i, {"ntfy" => nil} => /notify.ntfy.url is missing/,
        {"webhook" => {"url" => "example.org"}} => /notify.webhook.url must be an address/, {"email" => {"to" => "me"}} => /notify.email is not a setting/,
        {"ntfy" => {"url" => "https://example.org/", "token" => "/etc/a", "token_file" => "/etc/a"}} => /token and token_file say the same/,
        {"telegram" => {"chat" => "1", "token_json" => "/srv/a.json"}} => /token_path is missing/,
        {"ntfy" => {"url" => "https://example.org/", "token_path" => ["a"]}} => /token_path .* needs token_json/
      }.each do |ways, sentence|
        told = problems(file(notify: ways))
        expect(told).to contain_exactly(sentence)
        expect(told.first).not_to include "hunter2"
      end
    end
  end

  describe "plugins" do
    def plugin(settings) = file(plugins: {"chat" => settings})

    it "get their settings as they are written, and places where secrets are" do
      found = parse(plugin("settings" => {"room" => 7, "quiet" => false},
        "secrets" => {"token" => "/etc/belay/chat", "key" => {"file" => "/srv/chat/settings.json", "json" => ["bots", "key"]}})).plugins["chat"]
      expect(found.settings).to eq("room" => 7, "quiet" => false)
      expect(found.secrets).to eq("token" => Belay::Settings::Secret.new(file: "/etc/belay/chat"),
        "key" => Belay::Settings::Secret.new(file: "/srv/chat/settings.json", json: %w[bots key]))
    end

    it "need no settings at all" do
      expect(parse(plugin(nil)).plugins["chat"]).to have_attributes(settings: {}, secrets: {})
    end

    it "never find a secret in belay.yml, and Belay does not repeat it" do
      [
        {"secrets" => {"token" => "hunter2"}}, {"secrets" => {"token" => ["hunter2"]}}, {"settings" => {"bot_token" => "hunter2"}},
        {"settings" => {"server" => "https://me:hunter2@example.org/"}}, {"settings" => {"rooms" => [{"password" => "hunter2"}]}}
      ].each do |settings|
        told = problems(plugin(settings))
        expect(told).to contain_exactly(%r{/etc/belay/secrets/chat-})
        expect(told.first).not_to include "hunter2"
      end
      expect(problems(file(entry("versions" => {"chat" => {"token" => "hunter2"}})))).to contain_exactly(/photos: versions.chat.token looks like a secret/)
    end

    it "have simple names" do
      expect(problems(file(plugins: {"My Chat" => nil}))).to contain_exactly(/\Aplugins.My Chat is not the name of a plugin/)
      expect(problems(file(entry("versions" => {"NPM" => nil})))).to contain_exactly(/\Aphotos: versions.NPM is not the name of a plugin/)
    end

    it "need the file and the keys of a secret inside JSON" do
      expect(problems(plugin("secrets" => {"token" => {"file" => "/srv/a.json"}}))).to contain_exactly(/secrets.token.json is missing/)
    end
  end
end
