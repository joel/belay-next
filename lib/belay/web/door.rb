# frozen_string_literal: true

require "fileutils"
require "json"
require "openssl"
require "securerandom"

module Belay
  module Web
    # The one account: its password, its sessions, and the setup code for the first visit. The files and their formats
    # are those of the first generation, so a password and a session survive the upgrade.
    #
    # The command line prints the setup code, so this file must load without the web gems.
    class Door
      DAYS = 30
      LENGTH = 10..200 # of a password

      # For `belay setup-code`, on the server.
      def self.code(env)
        new(Settings.from(env).data).setup_code or raise Fail, "There is a password already, so there is no setup code any more."
      rescue SystemCallError => e
        raise Fail, "The data folder of the page cannot be used: #{e.message}"
      end

      def initialize(folder, clock: Time)
        @folder, @clock, @files, @scrypt = folder, clock, Mutex.new, Mutex.new
        FileUtils.mkdir_p(folder)
        write("setup-code", "#{Array.new(4) { SecureRandom.hex(2) }.join("-")}\n") unless account? || setup_code
      end

      def account? = !account.nil?

      # For somebody who can read files on the server. Nil once a password is set.
      def setup_code
        File.read(path("setup-code")).strip unless account?
      rescue Errno::ENOENT
        nil
      end

      def code?(text)
        code = setup_code
        !code.nil? && same?(text.strip, code)
      end

      # Sets the first password. False when somebody else was faster.
      def claim(password)
        @files.synchronize do
          next false if account?
          store(password)
          true
        end
      end

      # A new password ends every session, because it is often changed out of worry.
      def change_password(password) = @files.synchronize { store(password) }

      def password?(text)
        saved = account
        !saved.nil? && same?(scramble(text, saved[:salt]), saved[:hash])
      end

      # Starts a session and returns its secret. Only a hash of it is stored.
      def open
        token = SecureRandom.urlsafe_base64(32)
        change_sessions { it[digest(token)] = @clock.now.to_f + DAYS * 86_400 }
        token
      end

      def knows?(token) = !token.to_s.empty? && sessions.fetch(digest(token), 0) > @clock.now.to_f

      def close(token) = change_sessions { it.delete(digest(token.to_s)) }

      # A browser that has signed in before gets a badge. It opens nothing; it only keeps the guesses of strangers from
      # counting against the owner. Nobody can forge one, and a new password makes all old ones worthless.
      def badge
        number = SecureRandom.hex(16)
        "#{number}.#{seal(number)}"
      end

      # The number on a genuine badge, otherwise nil.
      def badge_number(badge)
        number, seal = badge.to_s.split(".", 2)
        number if account? && seal && same?(seal, seal(number))
      end

      private

      def account = read("account.json")

      def sessions = (read("sessions.json") || {}).transform_keys(&:to_s)

      def store(password)
        salt = SecureRandom.hex(16)
        write("account.json", JSON.generate(salt:, hash: scramble(password, salt)))
        write("sessions.json", "{}")
        FileUtils.rm_f(path("setup-code"))
      end

      def change_sessions
        @files.synchronize do
          open = sessions.select { |_, ends| ends > @clock.now.to_f }
          yield open
          write("sessions.json", JSON.generate(open))
        end
      end

      # One at a time: each needs 32 MB and a tenth of a second, and strangers can ask for it.
      def scramble(password, salt)
        @scrypt.synchronize do
          OpenSSL::KDF.scrypt(password, salt: [salt].pack("H*"), N: 2**15, r: 8, p: 1, length: 64).unpack1("H*")
        end
      end

      def seal(number) = OpenSSL::HMAC.hexdigest("SHA256", account[:hash], "badge #{number}")

      def digest(token) = OpenSSL::Digest::SHA256.hexdigest(token)

      def same?(one, other) = OpenSSL.secure_compare(one, other)

      def read(name)
        JSON.parse(File.read(path(name)), symbolize_names: true)
      rescue Errno::ENOENT, JSON::ParserError
        nil
      end

      def write(name, text) = DurableFile.write(path(name), text)

      def path(name) = File.join(@folder, name)
    end
  end
end
