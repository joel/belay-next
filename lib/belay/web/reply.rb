# frozen_string_literal: true

module Belay
  module Web
    # The answers that Belay gives: a page, or the way to another page.
    module Reply
      HTML = {"content-type" => "text/html; charset=utf-8"}.freeze

      def self.page(view, status: 200, cookies: [])
        [status, with(HTML, cookies), [view.call]]
      end

      # 303, so that loading the next page again never repeats a button.
      def self.to(path, cookies: []) = [303, with({"location" => path}, cookies), []]

      # Somebody followed a link from another site, such as a message that Belay sent. The strict cookie stays at home for
      # such a request, so the owner would have to sign in again. This asks for the same address once more, from here. The mark
      # says that it was done: some browsers call the second visit one from elsewhere, too, and would never come to an end.
      def self.once_more(path)
        [200, HTML.merge("refresh" => "0;url=#{path}?#{Visit::AGAIN}=1"), ["<!doctype html><title>Belay</title><p>One moment.</p>"]]
      end

      def self.with(headers, cookies) = cookies.empty? ? headers : headers.merge("set-cookie" => cookies)
      private_class_method :with
    end
  end
end
