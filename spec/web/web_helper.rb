# frozen_string_literal: true

require "cgi"
require "rack/mock"
require "tmpdir"

# A browser for these specs: it keeps its cookies, sends the headers a real one sends, and speaks to the page directly.
class Browser
  attr_reader :last, :cookies

  def initialize(app, address: "192.0.2.10", host: "belay.test")
    @app, @address, @host, @cookies = app, address, host, {}
  end

  def get(path, **headers) = ask("GET", path, headers:)

  def post(path, fields = {}, **headers)
    ask("POST", path, :headers => {"HTTP_ORIGIN" => "http://#{@host}"}.merge(headers), :input => Rack::Utils.build_query(fields),
      "CONTENT_TYPE" => "application/x-www-form-urlencoded")
  end

  def follow = get(last["location"])

  # What a person reads, without the tags.
  def text = CGI.unescapeHTML(last.body.gsub(/<[^>]+>/, " ")).gsub(/\s+/, " ")

  # Presses the button of the form that leads to this address, with everything the form holds.
  def press(action, **more)
    form = last.body[%r{<form[^>]*action="#{Regexp.escape(action)}(?:#[^"]*)?".*?</form>}m] or raise "no form for #{action}"
    fields = form.scan(/<input type="hidden" name="([^"]*)" value="([^"]*)"/).to_h
    post(action, fields.merge(more.transform_keys(&:to_s)))
  end

  private

  def ask(method, path, headers:, **options)
    cookie = @cookies.map { |name, value| "#{name}=#{value}" }.join("; ")
    env = Rack::MockRequest.env_for(path, :method => method, "HTTP_HOST" => @host, "REMOTE_ADDR" => @address, "HTTP_COOKIE" => cookie, **options)
    @last = Rack::MockResponse[*@app.call(env.merge(headers.transform_keys(&:to_s)))]
    Array(@last.headers["set-cookie"]).flat_map { it.split("\n") }.each do |line|
      name, value = line.split(";").first.split("=", 2)
      line.include?("Max-Age=0") ? @cookies.delete(name) : @cookies[name] = value
    end
    @last
  end
end

# A clock that only moves when a spec turns it.
class TurnedClock
  attr_accessor :now

  def initialize(now = Time.new(2027, 1, 10, 12, 0, 0, "+01:00")) = @now = now
  def turn(seconds) = @now += seconds
end

module WebHelper
  Settings = Belay::Web::Settings

  def page_for(client, door: nil, **settings)
    Belay::Web::App.new(engine: Belay::Web::Contact.new(client), settings: Settings.new(**settings), door:)
  end
end

RSpec.configure { it.include WebHelper, file_path: %r{spec/web} }
