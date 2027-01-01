# frozen_string_literal: true

module Acceptance
  module Drivers
    # This generation. The suite speaks the language of docs/internals/api.md, so there is nothing to translate.
    class Current
      ROOT = File.expand_path("../../../..", __dir__)

      def name = "this generation"
      def helper_images = ["curlimages/curl:8.16.0"]
      def command(*words) = [ENV.fetch("BELAY_COMMAND", "#{ROOT}/bin/belay"), *words]
      def env = {"BUNDLE_GEMFILE" => "#{ROOT}/Gemfile"}
      def settings(settings) = settings
      def question(action, arguments) = {do: action, **arguments}
      def step(step) = step
      def answer(_action, answer) = answer
      def go_back = "go-back"
      def home = ROOT

      # From inside the container of the web page: does the engine answer?
      def ask_from_the_web
        script = 'UNIXSocket.open(ENV.fetch("BELAY_SOCKET")) { it.puts(%({"do": "overview"})); puts JSON.parse(it.gets)["ok"] }'
        ["ruby", "-rsocket", "-rjson", "-e", script]
      end

      def plugins? = true
      def weakness(_id) = nil
    end
  end
end
