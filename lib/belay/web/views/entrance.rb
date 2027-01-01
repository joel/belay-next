# frozen_string_literal: true

module Belay
  module Web
    module Views
      # Signing in, the first visit, and a new password. Three small forms that look like one.
      class Entrance < Page
        # kind: :login, :setup or :password · error: what was wrong with the last try · back: where to go afterwards
        # named: false when nobody said under which address the page lives
        def initialize(frame:, kind:, error: nil, back: nil, named: true)
          super(frame:)
          @kind, @error, @back, @named = kind, error, back, named
        end

        private

        def live? = false
        def inside? = @kind == :password
        def name = {login: "Sign in", setup: "Welcome", password: "Password"}[@kind]
        def body_class = "narrow"

        def body_content
          header(class: "head") do
            h1 { {login: "Sign in", setup: "Welcome to Belay", password: "Change the password"}[@kind] }
            p(class: "lead") { lead }
          end
          p(class: "notice notice-failed", role: "alert", id: "error") { @error } if @error
          form(method: "post", action: {login: "/login", setup: "/setup", password: "/account"}[@kind], class: "entrance") do
            input(type: "hidden", name: "back", value: @back) if @back
            # There is only one account. Password managers want a name for it all the same.
            input(type: "text", name: "username", value: "owner", autocomplete: "username", hidden: true)
            send(:"#{@kind}_fields")
          end
        end

        def lead
          {
            login: "Belay keeps your services up to date, and brings them back when an update goes wrong.",
            setup: "First prove that this server is yours. Then choose the password for this page.",
            password: "This signs out every other browser. This one stays signed in."
          }[@kind]
        end

        def login_fields
          password_field("password", "Password", autocomplete: "current-password", autofocus: true)
          button(class: "button button-main") { "Sign in" }
          details(class: "small") do
            summary { "Forgot it?" }
            p { "Delete account.json in the data folder of the web page, and restart the page. Then set it up again with a new code." }
          end
        end

        def setup_fields
          div(class: "field") do
            label(for: "code") { "Setup code" }
            p(class: "small quiet", id: "code-help") do
              plain "Only somebody on the server can read it: "
              code { "docker exec belay-web belay setup-code" }
            end
            input(id: "code", name: "code", required: true, autofocus: true, autocomplete: "off", autocapitalize: "off", spellcheck: "false", aria_describedby: "code-help", class: "input-code")
          end
          new_password
          button(class: "button button-main") { "Set the password" }
          name_of_its_own unless @named
        end

        # Cookies do not know ports. Nothing in a cookie can change that, so the owner has to know.
        def name_of_its_own
          p(class: "small quiet") do
            plain "Do other apps run at this host name, on other ports? Browsers show them your sign-in to Belay as well. Then give Belay a name of its own, and write it into "
            code { "BELAY_URL" }
            plain "."
          end
        end

        def password_fields
          password_field("current", "The password now", autocomplete: "current-password")
          new_password
          button(class: "button button-main") { "Change it" }
        end

        def new_password
          password_field("password", "New password", help: "At least #{Door::LENGTH.min} characters. A few unrelated words are easy to remember and hard to guess.", autocomplete: "new-password", minlength: Door::LENGTH.min)
          password_field("again", "The same again", autocomplete: "new-password")
        end

        def password_field(name, text, autocomplete:, help: nil, **)
          div(class: "field") do
            label(for: name) { text }
            p(class: "small quiet", id: "#{name}-help") { help } if help
            input(id: name, name:, type: "password", required: true, maxlength: Door::LENGTH.max, autocomplete:, aria_describedby: help && "#{name}-help", **)
          end
        end
      end
    end
  end
end
