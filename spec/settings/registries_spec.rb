# frozen_string_literal: true

RSpec.describe "The registries in belay.yml" do
  include SettingsHelpers

  key = "ed25519:#{["k" * 32].pack("m0")}"
  other, third, fourth, fifth = %w[o p q r].map { "ed25519:#{[it * 32].pack("m0")}" }
  host_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPlaceholder"

  # As it stands in the file, where names are texts.
  define_method(:written) { |**top| JSON.parse(JSON.generate(file(**top))) }
  define_method(:registries) { |given| parse(written(registries: given)).registries }
  define_method(:refused) { |given| problems(written(registries: given)) }

  it "are places with a key, and the public one is not among them because it is always there" do
    expect(parse(file).registries).to eq({})
    found = registries("shed" => {url: "/srv/plugins", key:}, "team" => {url: "https://plugins.example.org/", key: [other, third], login: "/etc/belay/secrets/team", page: false},
      "home" => {url: "git@git.example.org:me/plugins.git", key: fourth, login: "/etc/belay/secrets/home", host_key:}, "port" => {url: "ssh://git@git.example.org:2222/me/plugins.git", key: fifth, login: "/x", host_key:})
    expect(found["shed"]).to have_attributes(url: "/srv/plugins", keys: [key], login: nil, page: true)
    expect(found["team"]).to have_attributes(keys: [other, third], page: false, login: have_attributes(file: "/etc/belay/secrets/team"))
    expect(found["home"]).to have_attributes(host_key:, login: have_attributes(file: "/etc/belay/secrets/home"))
    expect(found["port"].url).to include ":2222/"
  end

  it "can do without the public one, and cannot change it" do
    expect(registries("belay" => "off")).to eq("belay" => nil)
    expect(refused("belay" => {url: "https://evil.example.org/", key:})).to contain_exactly(/its address is built in.*The only word for it is off/)
  end

  it "need an address that Belay can use, and a key" do
    {
      {url: "/srv/plugins"} => /key is missing/, {key:} => /url is missing/, {url: "/srv/plugins", key: "ed25519:short"} => /key must be ed25519/,
      {url: "ftp://example.org/", key:} => /url must be/, {url: "https://me:word@example.org/", key:} => /A login belongs in a file/, {url: "srv/plugins", key:} => /url must be/,
      {url: "git@git.example.org:me/x.git", key:, login: "/x"} => /host_key is missing/, {url: "git@git.example.org:me/x.git", key:, host_key:} => /login is missing/,
      {url: "git@git.example.org:-x", key:, login: "/x", host_key:} => /url must be/, {url: "git@git.example.org:me/x.git", key:, login: "/x", host_key: "AAAA"} => /host_key must be/,
      {url: "/srv/plugins", key:, login: "/x"} => /a folder needs none/, {url: "https://example.org/", key:, host_key:} => /only for an address of git/,
      {url: "/srv/plugins", key:, pages: false} => /pages/
    }.each { |settings, sentence| expect(refused("home" => settings)).to include(sentence), "#{settings} gave #{refused("home" => settings)}" }
    ["direct", "Home", "a/b", "x" * 50].each { |name| expect(refused(name => {url: "/srv/plugins", key:})).to include(/is not a name for a registry/), name }
  end

  it "each have a key of their own, because whoever serves one could serve the list of the other" do
    given = {"home" => {url: "/srv/home", key: [key, other]}, "team" => {url: "/srv/team", key: [third, key]}, "shed" => {url: "/srv/shed", key: fourth}}
    expect(refused(given)).to contain_exactly(/registries\.team\.key is also a key of home\. Whoever serves one of the two could serve the list of the other/)
  end

  it "can be named by a plugin, and has to exist then" do
    plugin = ->(from, **more) { written(plugins: {"gotify" => {from:}}, **more) }
    expect(parse(plugin["home", registries: {"home" => {url: "/srv/plugins", key:}}]).plugins["gotify"].from).to eq "home"
    expect(%w[belay direct].map { parse(plugin[it]).plugins["gotify"].from }).to eq %w[belay direct]
    expect(parse(written(plugins: {"gotify" => {settings: {a: "b"}}})).plugins["gotify"].from).to be_nil
    expect(problems(plugin["hone", registries: {"home" => {url: "/srv/plugins", key:}}])).to contain_exactly(/hone/)
  end
end
