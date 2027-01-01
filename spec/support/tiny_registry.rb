# frozen_string_literal: true

require "digest"
require "json"

# A container registry of a few lines. It knows what publish was told, and it can be as strict or as strange as real ones.
#
#   registry = tiny_registry(token: "open")
#   registry.publish("team/app", "1.0.0", created: "2026-12-01T10:00:00Z")
#   Belay::Sources::Registry.new.tags("#{registry.host}/team/app")
class TinyRegistry
  INDEX = "application/vnd.oci.image.index.v1+json"
  IMAGE = "application/vnd.oci.image.manifest.v1+json"

  attr_accessor :page, :status, :silent_about_digests
  attr_reader :tags

  # token: what its token service hands out · login: who gets one, such as "ann:secret" · basic: no tokens, only the login
  def initialize(token: nil, login: nil, basic: false)
    @token, @login, @basic, @page = token, login, basic, 1000
    @tags, @texts = Hash.new { |all, name| all[name] = {} }, {}
  end

  attr_accessor :server

  def host = server.host

  def requests = server.requests

  # created: one date, or {cpu => date} for an index. Returns the digest.
  def publish(name, tag, created: "2026-12-01T10:00:00Z")
    @tags[name][tag] = created.is_a?(Hash) ? index(created) : image(created)
  end

  def answer(ask)
    return token(ask) if ask.path == "/token"
    return [@status, {}, "{}"] if @status
    return refuse(ask) unless welcome?(ask)
    case ask.path
    when %r{\A/v2/(.+)/tags/list\z} then list($1, ask)
    when %r{\A/v2/(.+)/manifests/(.+)\z} then text(@tags[$1][$2] || $2, ask)
    when %r{\A/v2/(.+)/blobs/(.+)\z} then [307, {"Location" => "/storage/#{$2}"}, ""]
    when %r{\A/storage/(.+)\z} then text($1, ask)
    else [404, {}, "{}"]
    end
  end

  private

  def keep(content)
    body = JSON.generate(content)
    "sha256:#{Digest::SHA256.hexdigest(body)}".tap { @texts[it] = body }
  end

  def image(created) = keep("mediaType" => IMAGE, "config" => {"digest" => keep("created" => created)})

  def index(dates)
    about_the_build = {"digest" => "sha256:#{"0" * 64}", "platform" => {"os" => "unknown", "architecture" => "unknown"}}
    images = dates.map { |cpu, date| {"digest" => image(date), "platform" => {"os" => "linux", "architecture" => cpu}} }
    keep("mediaType" => INDEX, "manifests" => [about_the_build, *images])
  end

  def text(digest, ask)
    body = @texts[digest] or return [404, {}, "{}"]
    return [406, {}, "{}"] if ask.path.include?("/manifests/") && !ask.headers["accept"].to_s.include?(IMAGE)
    [200, silent_about_digests ? {} : {"Docker-Content-Digest" => digest}, body]
  end

  def list(name, ask)
    return [404, {}, "{}"] unless @tags.key?(name)
    all = @tags[name].keys
    from = ask.query["last"] ? all.index(ask.query["last"]) + 1 : 0
    shown = all[from, @page]
    more = (from + @page < all.size) ? {"Link" => "</v2/#{name}/tags/list?n=#{@page}&last=#{shown.last}>; rel=\"next\""} : {}
    [200, more, JSON.generate("name" => name, "tags" => shown)]
  end

  def welcome?(ask)
    return true if ask.path.start_with?("/storage/")
    return ask.headers["authorization"] == basic if @basic
    @token.nil? || ask.headers["authorization"] == "Bearer #{@token}"
  end

  def refuse(ask)
    name = ask.path[%r{\A/v2/(.+)/(?:tags|manifests|blobs)/}, 1]
    how = @basic ? 'Basic realm="here"' : %(Bearer realm="#{server.url}/token",service="tiny",scope="repository:#{name}:pull")
    [401, {"WWW-Authenticate" => how}, "{}"]
  end

  def token(ask)
    return [401, {}, "{}"] if ask.headers["authorization"] && ask.headers["authorization"] != basic
    return [403, {}, "{}"] if @login && ask.headers["authorization"].nil?
    [200, {}, JSON.generate("token" => @token)]
  end

  def basic = "Basic #{[@login].pack("m0")}"
end

module TinyRegistries
  def tiny_registry(**)
    TinyRegistry.new(**).tap { |registry| registry.server = tiny_server { registry.answer(it) } }
  end
end

RSpec.configure { it.include TinyRegistries }
