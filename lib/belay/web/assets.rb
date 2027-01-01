# frozen_string_literal: true

require "digest"

module Belay
  module Web
    # The style, the script, the fonts and the icons. They are read once at the start, so a request can only ever name a
    # file from this list and never a path.
    class Assets
      FOLDER = File.join(__dir__, "assets")
      TYPES = {
        ".css" => "text/css; charset=utf-8", ".js" => "text/javascript; charset=utf-8", ".svg" => "image/svg+xml",
        ".png" => "image/png", ".woff2" => "font/woff2", ".txt" => "text/plain; charset=utf-8"
      }.freeze

      File = Data.define(:type, :bytes, :tag)

      def initialize(folder = FOLDER)
        @files = Dir.glob("**/*.{#{TYPES.keys.join(",").delete(".")}}", base: folder).to_h do |name|
          bytes = ::File.binread(::File.join(folder, name))
          [name, File.new(type: TYPES.fetch(::File.extname(name)), bytes:, tag: %("#{Digest::SHA256.hexdigest(bytes)[0, 16]}"))]
        end
      end

      def call(env)
        file = @files[env["PATH_INFO"].delete_prefix("/assets/")]
        return [404, {"content-type" => "text/plain"}, ["Not here.\n"]] unless file
        # "no-cache" means: keep it, but ask each time whether it is still the same. So a new version shows at once.
        headers = {"content-type" => file.type, "etag" => file.tag, "cache-control" => "no-cache"}
        return [304, headers, []] if env["HTTP_IF_NONE_MATCH"] == file.tag
        [200, headers, [file.bytes]]
      end
    end
  end
end
