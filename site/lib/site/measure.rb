# frozen_string_literal: true

module Site
  # Width and height of a picture, so that the page keeps its place free and does not jump.
  module Measure
    module_function

    def of(path)
      bytes = File.binread(path, 32)
      return bytes[16, 8].unpack("NN") if bytes.start_with?("\x89PNG".b)
      raise Mistakes, ["#{path} must be a PNG or WebP picture"] unless bytes[0, 4] == "RIFF" && bytes[8, 4] == "WEBP"
      webp(bytes)
    end

    # WebP writes the size in three ways: with extras, lossy and lossless.
    def webp(bytes)
      case bytes[12, 4]
      when "VP8X" then [bytes[24, 3], bytes[27, 3]].map { "#{it}\0".unpack1("V") + 1 }
      when "VP8 " then bytes[26, 4].unpack("vv").map { it & 0x3fff }
      when "VP8L" then bytes[21, 4].unpack1("V").then { [(it & 0x3fff) + 1, ((it >> 14) & 0x3fff) + 1] }
      end
    end
  end
end
