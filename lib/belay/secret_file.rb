# frozen_string_literal: true

require "json"

module Belay
  # Reads a secret at the moment it is needed, and keeps it nowhere. So a new token counts at once, and no dump of the
  # engine's objects can hold one.
  module SecretFile
    module_function

    # where: anything with file, and json, the keys that lead to the value inside a JSON file of another program
    def read(where)
      text = File.read(where.file)
      value = where.json.empty? ? text.strip : where.json.reduce(JSON.parse(text)) { |inside, key| inside.fetch(key) }
      raise Fail, "the secret in #{where.file} is empty" if value.to_s.empty?
      raise Fail, "the secret in #{where.file} has more than one line" if value.to_s.match?(/[[:cntrl:]]/)
      value.to_s
    rescue JSON::ParserError, KeyError, TypeError, NoMethodError
      raise Fail, "there is no value at #{where.json.join(" > ")} in #{where.file}"
    rescue SystemCallError => e
      raise Fail, "the secret #{where.file} cannot be read: #{e.class.name.split("::").last}"
    end
  end
end
