# frozen_string_literal: true

RSpec.describe Belay::Docker::Images do
  let(:old) { "sha256:#{"a" * 64}" }
  let(:here) { {} }
  # As much of Docker as this needs: names, and what they stand for. An image goes with its last name.
  let(:daemon) do
    Class.new(Struct.new(:here)) do
      def image(name) = here[name] || here.values.find { it["Id"] == name }

      def docker(*words, **)
        case words
        in ["tag", id, name] then image(id).then { |one| one["RepoTags"] << name and here[name] = one }
        in ["image", "ls", *] then here.keys.grep(/\Abelay-keep/).join("\n")
        end
      end

      def try(_, name)
        one = image(name)
        names = (name == one["Id"]) ? one["RepoTags"].dup : [name]
        names.each { one["RepoTags"].delete(it) && here.delete(it) }
      end
    end.new(here)
  end
  let(:images) { described_class.new(daemon) }

  def add(name, id: "i1", digest: old, tags: [name]) = here[name] = {"Id" => id, "RepoDigests" => ["example/wiki@#{digest}"], "RepoTags" => tags}

  def keep = images.keep("example/wiki@#{old}", as: ["Wiki", "app", "1.0 beta"])

  it "gives an image a name that the next build of the same version does not take away" do
    add("example/wiki@#{old}")
    keep
    expect(here.keys.last).to eq "belay-keep/wiki/app:1.0-beta-aaaaaaaa"
  end

  it "deletes one that nobody needs, although it still has its digest as a name" do
    add("example/wiki@#{old}")
    keep
    images.forget("Wiki", needed: [old])
    expect(here.size).to eq 2
    images.forget("Wiki", needed: ["sha256:#{"b" * 64}"])
    expect(here).to be_empty
  end

  it "leaves one that the owner has given a name" do
    add("example/wiki:1.0")
    images.keep("example/wiki:1.0", as: %w[wiki app 1.0])
    images.forget("wiki", needed: [])
    expect(here.keys).to eq ["example/wiki:1.0"]
  end
end
