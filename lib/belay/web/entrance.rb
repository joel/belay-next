# frozen_string_literal: true

module Belay
  module Web
    # Signing in and out, the first visit, and a new password.
    class Entrance
      TIRED = "Too many wrong tries. Wait 15 minutes."
      STALE = "Open this page again, and retry."

      # named: the owner gave the page a host name of its own, in BELAY_URL
      def initialize(door:, named: true, brake: Brake.new)
        @door, @named, @brake = door, named, brake
      end

      def inside?(visit) = @door.knows?(visit.session)

      # Sends somebody who is not signed in to the right form, and remembers where they wanted to go.
      def show_in(visit)
        return Reply.once_more(visit.own_path(visit.path)) if visit.worth_again?
        return Reply.to("/setup") unless @door.account?
        back = visit.own_path(visit.path)
        words = {"back" => (back unless back == "/" || !visit.get?), Visit::AGAIN => ("1" if visit.again?)}.compact
        Reply.to(words.empty? ? "/login" : "/login?#{Rack::Utils.build_query(words)}")
      end

      def login(visit)
        return Reply.to("/setup") unless @door.account?
        back = visit.own_path(visit.get? ? visit.query("back") : visit.field("back"))
        return Reply.once_more("/login") if visit.worth_again?
        return Reply.to(back) if inside?(visit)
        return form(visit, :login, back:) if visit.get?
        case guess(visit) { @door.password?(given(visit, "password")) }
        when :tired then form(visit, :login, TIRED, back:, status: 429)
        when false then form(visit, :login, "That password is not right.", back:, status: 403)
        else let_in(visit, back)
        end
      end

      def setup(visit)
        return Reply.to("/") if @door.account?
        return form(visit, :setup) if visit.get?
        case guess(visit) { @door.code?(given(visit, "code")) }
        when :tired then return form(visit, :setup, TIRED, status: 429)
        when false then return form(visit, :setup, "That is not the setup code. It is written on the server.", status: 403)
        end
        wrong = fault_in_new_password(visit)
        return form(visit, :setup, wrong, status: 422) if wrong
        @door.claim(given(visit, "password")) ? let_in(visit, "/") : Reply.to("/login")
      end

      # For somebody who is signed in already. The old password is asked again, in case they walked away from the screen.
      def password(visit, frame)
        return Reply.page(Views::Entrance.new(frame:, kind: :password)) if visit.get?
        again = ->(error, status) { Reply.page(Views::Entrance.new(frame:, kind: :password, error:), status:) }
        case guess(visit) { @door.password?(given(visit, "current")) }
        when :tired then return again.call(TIRED, 429)
        when false then return again.call("The password now is not right.", 403)
        end
        wrong = fault_in_new_password(visit)
        return again.call(wrong, 422) if wrong
        @door.change_password(given(visit, "password"))
        let_in(visit, "/")
      end

      # Asked once more before something that counts. true, false, or :tired after too many wrong tries.
      def sure?(visit) = guess(visit) { @door.password?(given(visit, "password")) }

      def logout(visit)
        @door.close(visit.session) if visit.session
        Reply.to("/login", cookies: [visit.cookie("belay", "", days: 0)])
      end

      private

      def guess(visit, &) = @brake.try(visit.address, badge: @door.badge_number(visit.badge), &)

      # Longer texts are cut, so that nobody can keep the server busy with them.
      def given(visit, name) = visit.field(name).to_s[0, Door::LENGTH.max + 1]

      def fault_in_new_password(visit)
        password = given(visit, "password")
        return "The password needs at least #{Door::LENGTH.min} characters." if password.size < Door::LENGTH.min
        return "The password can have at most #{Door::LENGTH.max} characters." if password.size > Door::LENGTH.max
        "The two new passwords are not the same." if password != given(visit, "again")
      end

      def let_in(visit, path)
        Reply.to(path, cookies: [visit.cookie("belay", @door.open, days: Door::DAYS), visit.cookie("belay-known", @door.badge, days: 400)])
      end

      def form(visit, kind, error = nil, back: nil, status: 200)
        frame = Frame.new(look: visit.look, path: visit.path)
        Reply.page(Views::Entrance.new(frame:, kind:, error:, back:, named: @named), status:)
      end
    end
  end
end
