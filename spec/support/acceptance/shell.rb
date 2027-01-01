# frozen_string_literal: true

require "open3"

module Acceptance
  # Runs a program to its end. The suite talks to Docker and to Belay the way a person does, so this is most of its power.
  module Shell
    Result = Data.define(:status, :out, :err) do
      def ok? = status.zero?
      def said = [out, err].join("\n").strip
    end

    module_function

    def run(*words, env: {}, dir: Dir.pwd, input: nil)
      out, err, status = Open3.capture3(env, *words.map(&:to_s), chdir: dir.to_s, stdin_data: input.to_s)
      Result.new(status: status.exitstatus || 128 + status.termsig, out:, err:)
    end

    def run!(*words, **)
      result = run(*words, **)
      raise "#{words.first(6).join(" ")} failed (#{result.status}): #{result.said}" unless result.ok?
      result.out.strip
    end
  end
end
