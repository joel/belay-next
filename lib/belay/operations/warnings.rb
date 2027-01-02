# frozen_string_literal: true

module Belay
  module Operations
    # Asks the plugins that know warnings, once a day for each service, and tells the owner what is new. It reads and tells, and
    # that is all: nothing here touches a plan, a run or a service (ADR-0017). Engine::Hurry reads what is kept (ADR-0019).
    class Warnings
      DAY = 24 * 60 * 60
      HOUR = 60 * 60 # seconds until a plugin is asked again that gave no answer
      FEW = 5 # new ones that are told one by one; more of them are one message
      LULL = 10 * 60 # seconds until somebody looks whether anything is due again; looking reads every plugin.yml

      def initialize(ports, services:, log: ->(_) {})
        @ports, @services, @log = ports, services, log
        @round, @silent, @refused, @answers = [], {}, {}, {}
      end

      # Asks one plugin about one service, when that is due. Returns true when it did, so that more important work can come
      # before the next one.
      def call
        @round = due if @round.empty?
        question = @round.shift or return false
        ask(question)
        true
      rescue => e
        # Whatever is wrong with a warning must not keep the engine from its work.
        @log.call("no warnings: #{Redaction.hide(e.is_a?(Fail) ? e.message : "#{e.class}: #{e.message}")}")
        false
      end

      private

      Question = Data.define(:warner, :service, :version, :about)
      private_constant :Question

      def storage = @ports.storage

      def store = storage.warnings

      def now = @ports.clock.now

      # The questions whose day is over, the oldest first.
      def due
        return [] if @lull&.>(now) && @lull - now <= LULL # the clock can have been wrong
        @lull = now + LULL
        known = store.all.to_h { [[it.service_id, it.plugin], it] }
        questions = questions()
        (known.keys - questions.map { [it.service.id, it.warner.name] }).each { store.forget(*it) }
        open = questions.select { due?(it, known[[it.service.id, it.warner.name]]) }
        open.sort_by { known[[it.service.id, it.warner.name]]&.due_at || Time.at(0) }
      end

      def questions
        warners = @ports.plugins.warners
        return [] if warners.empty?
        @services.values.flat_map do |service|
          care = storage.cares.fetch(service.id)
          next [] if care.version.nil? # nobody could say what is meant
          seen = care.seen(service)
          warners.filter_map do |warner|
            settings = warner.settings(seen) or next
            Question.new(warner:, service: seen, version: care.version, about: [settings, seen.github, seen.image, warner.made_of].inspect)
          end
        end
      end

      def due?(question, known)
        return false if @silent[question.warner.name]&.>(now) || @refused[key(question)]&.>(now)
        known.nil? || known.about != question.about || known.due_at <= now || known.due_at - now > DAY
      end

      def key(question) = [question.service.id, question.warner.name, question.about]

      # Written down before, so that a question which ends the engine is not the first one after the restart.
      def ask(question)
        service, plugin = question.service, question.warner.name
        store.wait(service.id, plugin, about: question.about, till: now + HOUR)
        list = answer(question)
        storage.transaction { keep(service, plugin, list) }
      rescue Refuse => e
        # Only the owner can help, so once a day is enough. It is not written down: after a repair comes a restart, and then
        # the plugin is asked at once.
        @refused[key(question)] = now + DAY
        store.wait(service.id, plugin, about: question.about, till: now)
        @log.call("#{service.id}: no warnings: #{e.message}")
      rescue Fail => e
        @round.reject! { it.warner.name == plugin } # it would say the same about the next service
        @silent[plugin] = now + HOUR
        @log.call("#{service.id}: no warnings: #{e.message}")
      end

      # Five proxies of one kind need one answer, and many who give it count the requests.
      def answer(question)
        @answers.select! { |_, (at, _)| (now - at).between?(0, HOUR) }
        @answers.fetch([question.warner.name, question.about]) { |same| @answers.store(same, [now, question.warner.call(question.service)]) }.last
      end

      # The first answer, and the first one about another version, can hold very much. That is one piece of news. So is any other
      # answer with many new ones, otherwise a plugin could fill the phone of the owner every day.
      def keep(service, plugin, list)
        before = store.all.find { it.service_id == service.id && it.plugin == plugin }&.version
        version = storage.cares.fetch(service.id).version
        store.save(service.id, plugin, list, version: version.text, due_at: now + DAY)
        news = Domain::Concerns.new(list, version).pressing(now.to_date).reject { store.told(service.id).include?(it.id) }
        return if news.empty?
        store.tell(service.id, news.map(&:id))
        fresh = before != version.text
        return publish(service, version, news, more: !fresh) if fresh || news.size > FEW
        news.each { publish(service, version, [it]) }
      end

      # more: whether the owner has heard of others about this version already
      def publish(service, version, news, more: false)
        about = "#{service.title} #{version}"
        text = news.one? ? "#{about} #{sentence(news.first)}" : "#{about} #{sum(news, more)} They are on its page."
        @ports.ledger.publish("warning.found", service, text, version: version.text, warnings: news.map(&:id), url: (news.first.url if news.one?))
      end

      def sentence(warning)
        return "has a known security hole#{" (#{warning.severity})" if warning.severity}: #{warning.title}" if warning.security?
        "#{ending(warning.on)}: #{warning.title}"
      end

      def sum(news, more)
        holes, ends = news.partition(&:security?)
        parts = [("has #{holes.size} #{"more " if more}known security #{(holes.size == 1) ? "hole" : "holes"}" if holes.any?), (ending(ends.map(&:on).min) if ends.any?)]
        "#{parts.compact.join(" and ")}."
      end

      def ending(day) = (day < now.to_date) ? "has had no repairs since #{day}" : "gets no more repairs after #{day}"
    end
  end
end
