# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Settings::ServiceEntry do
  def service(more = {}) = parse(file(entry(more))).services["photos"]

  def watched(more = {}) = {"mode" => "watch", "image" => "example/photos", "running" => {"container" => "photos"}}.merge(more).compact

  def refused(more) = problems(file(entry(more)))

  it "becomes a service of the domain" do
    found = service(
      "title" => "Photos", "about" => "Pictures", "group" => "Apps", "link" => "https://photos.example.org", "mode" => "auto", "majors" => "ask",
      "major" => 2, "wait_days" => 7, "keep" => 5, "file" => "photos.yml", "update" => %w[web worker], "with" => %w[db web],
      "data" => ["./files", "volume:db"], "ignore" => ["./cache"], "github" => "example/photos", "tag" => "{v}-alpine", "only" => '^2\.',
      "check" => {"url" => "http://192.0.2.7/", "host" => "photos.example.org", "status" => 403, "contains" => "ok", "log_fail" => '\bERR\b', "plugins" => {"pages" => {"at_least" => 3}}},
      "counts" => [{"in" => "db", "run" => ["psql", "-Atc", "select 1"], "what" => "the number of pictures"}, {"in" => "db", "run" => ["count"]}],
      "commands" => {"migrate" => ["app", "migrate"]}, "may_change" => ["MAIL_HOST"], "ready_seconds" => 1200, "stable_seconds" => 0
    )
    expect(found).to have_attributes(title: "Photos", about: "Pictures", group: "Apps", link: "https://photos.example.org", mode: :auto, majors: :ask,
      major_parts: 2, wait: 604_800, keep: 5, file: "photos.yml", updates: %w[web worker], companions: %w[db], data: ["./files", "volume:db"], ignore: ["./cache"],
      github: "example/photos", commands: {"migrate" => %w[app migrate]}, may_change: ["MAIL_HOST"], ready_seconds: 1200, stable_seconds: 0)
    expect(found.tags.releases(%w[2.1.0-alpine 2.1.0 3.0.0-alpine]).values).to eq ["2.1.0-alpine"]
    expect(found.check).to have_attributes(url: "http://192.0.2.7/", host: "photos.example.org", status: [403], contains: "ok",
      log_fail: /\bERR\b/, plugins: {"pages" => {"at_least" => 3}})
    expect(found.counts.map(&:what)).to eq ["the number of pictures", "the count in db"]
  end

  it "hurries for critical holes only when that is written, and only where updates go in by themselves" do
    expect(service("mode" => "auto")).not_to be_hurries
    expect(service("mode" => "auto", "hurry" => "critical")).to be_hurries
    expect(refused("mode" => "manual", "hurry" => "critical")).to contain_exactly(/hurry needs mode: auto/)
    expect(refused("mode" => "manual", "hurry" => "high")).to contain_exactly(/hurry must be never or critical/)
    expect(refused("mode" => "auto", "hurry" => "high")).to contain_exactly(/hurry must be never or critical, not 'high'/)
  end

  it "tells a plugin for warnings what it cannot find out, or to be quiet" do
    found = service("warnings" => {"some-list" => {"product" => "photos"}, "another" => "off", "third" => false})
    expect(found.warnings).to eq("some-list" => {"product" => "photos"}, "another" => nil, "third" => nil)
    expect(found.plugins).to eq("some-list" => {"product" => "photos"}) # nobody has to install one that is off
    expect(refused("warnings" => {"some-list" => "maybe"})).to contain_exactly(/warnings\.some-list must hold settings by name/)
  end

  it "says what to write instead" do
    {
      {"dir" => "photos"} => /dir must be a full path/, {"dir" => nil} => /dir is missing/, {"update" => "web"} => /write update: \[web\]\z/,
      {"data" => []} => /write data: none/, {"data" => "./files"} => %r{write data: \["./files"\]}, {"check" => nil} => /check needs a url/,
      {"check" => {"plugins" => {"pages" => nil}}} => /check needs a url/, {"check" => {"url" => "127.0.0.1:80"}} => /check.url must be an address/,
      {"check" => {"log_fail" => "ERR", "contains" => "ok"}} => /check.contains says what the url must answer/,
      {"check" => {"log_fail" => "("}} => /check.log_fail is not a valid pattern/, {"only" => "("} => /only is not a valid pattern/,
      {"tag" => "alpine"} => /tag needs \{v\} exactly once/, {"majors" => "never"} => /majors must be auto or ask/, {"mode" => "manuel"} => /Did you mean manual\?/, {"keep" => 0} => /keep must be a whole number of 1 or more/,
      {"major" => 9} => /major must be a whole number from 1 to 4/, {"github" => "https://github.com/example/photos"} => /must be owner\/repository/,
      {"image" => "example/photos:2"} => /write image: example\/photos,/, {"may_change" => ["MAIL HOST"]} => /'MAIL HOST' is not the name of a variable/,
      {"counts" => [{"in" => "db"}]} => /counts, entry 1: run is missing/, {"commands" => {"migrate" => "app migrate 'all of it'"}} => /write migrate: \[app, migrate, "all of it"\]\z/,
      {"commands" => {"migrate" => "app 'migrate"}} => /write migrate: \[app, migrate\]\z/, {"counts" => [{"in" => "db", "run" => "count rows"}]} => /write run: \[count, rows\]\z/,
      {"check" => {"url" => ""}} => /check needs a url/, {"check" => {"log_fail" => ""}} => /check needs a url/, {"dir" => ""} => /dir is missing/,
      {"link" => "javascript:alert(1)"} => /link must be an address/
    }.each { |settings, sentence| expect(refused(settings)).to contain_exactly(sentence), "#{settings} gave #{refused(settings)}" }
  end

  it "has a simple name" do
    %w[Photos my_photos -photos].each do |id|
      expect(problems("services" => {id => entry})).to contain_exactly(/#{id}: the name of a service has small letters/)
    end
  end

  describe "that is only watched" do
    it "needs to know what runs and what is newest, and nothing else" do
      expect(problems(file(watched))).to be_empty
      expect(problems(file(watched("running" => nil)))).to contain_exactly(/needs running.* running: \{ container: photos \}/)
      expect(problems(file(watched("image" => nil)))).to contain_exactly(/needs image, github or versions/)
      expect(problems(file(watched("image" => nil, "versions" => {"npm" => {"package" => "photos"}})))).to be_empty
    end

    def running(way) = parse(file(watched("running" => way))).services["photos"].running

    it "tells its version in one of four ways" do
      expect(running("container" => "db", "run" => ["db", "--version"])).to have_attributes(container: "db", run: ["db", "--version"])
      expect(running("url" => "http://127.0.0.1/version")).to have_attributes(url: "http://127.0.0.1/version", container: nil)
      expect(running("command" => ["app", "--version"])).to have_attributes(command: ["app", "--version"])
      expect(running("plugin" => {"router" => {"room" => 1}})).to have_attributes(plugin: {"router" => {"room" => 1}})
    end

    it "finds the version with the usual pattern or with its own" do
      expect(running("container" => "a").match.match("app 2.10.1 (x)")[1]).to eq "2.10.1"
      expect(running("container" => "a", "match" => "build (.+)").match.match("build 7.1")[1]).to eq "7.1"
    end

    it "cannot mix those ways" do
      {
        {"container" => "a", "url" => "http://127.0.0.1/"} => /name exactly one of/, {"match" => "(.+)"} => /name exactly one of/,
        {"url" => "http://127.0.0.1/", "run" => ["a"]} => /run is a command inside a container/,
        {"plugin" => {"a" => nil, "b" => nil}} => /name one plugin only/, {"container" => "a", "match" => "x"} => /round brackets/
      }.each { |way, sentence| expect(problems(file(watched("running" => way)))).to contain_exactly(sentence) }
    end
  end

  describe "in a folder with others" do
    def both(one, other) = {"services" => {"photos" => entry(one), "photos-db" => entry(other)}}

    it "may share the folder, however it is written" do
      found = parse(both({}, {"dir" => "/srv/apps/../apps/photos/", "update" => ["db"]})).services
      expect(found["photos-db"].folder).to eq found["photos"].folder
    end

    it "is found through a link" do
      Dir.mktmpdir do |root|
        Dir.mkdir("#{root}/real")
        File.symlink("#{root}/real", "#{root}/link")
        expect(problems(both({"dir" => "#{root}/real/photos"}, {"dir" => "#{root}/link/photos"}))).to contain_exactly(/already updates 'web'/)
      end
    end

    it "must agree on the compose file, and leave the services of others alone" do
      expect(problems(both({}, {"file" => "other.yml"}))).to contain_exactly(
        %r{\Aphotos-db: it shares /srv/apps/photos with photos, .* Write file: other.yml in both, or in neither\z},
        %r{\Aphotos-db: photos already updates 'web' in /srv/apps/photos}
      )
    end

    it "does not clash with one that is only watched" do
      expect(problems(both({}, watched("dir" => "/srv/apps/photos")))).to be_empty
    end
  end
end
