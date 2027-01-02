# frozen_string_literal: true

module Belay
  module Web
    module Views
      # The first page answers one question: is there anything for me to do? Then what comes next, and then everything
      # that needs nobody, as a quiet list.
      class Home < Page
        RECENT = 6
        MOVES = %w[waiting held planned paused].freeze

        def initialize(frame:)
          super
          @world = frame.overview
          @run, *@after = [@world[:running], *@world[:queue]].compact
          @moves, rest = @world[:services].partition { MOVES.include?(it[:status]) }
          @fresh, rest = rest.partition { it[:status] == "new" }
          @others = rest.reject { it[:status] == "running" }
        end

        private

        def again_after = (@run || @world[:checking]) ? 5 : 120

        def body_content
          hero
          running if @run
          calm if @moves.empty? && !@run && !@frame.halted
          empty if @world[:services].empty?
          moves if @moves.any?
          fresh if @fresh.any?
          others if @others.any?
          history if @world[:history].any?
        end

        def hero
          section(class: "hero", id: "hero") do
            h1 { @story.headline(@world) }
            p(class: "lead") { [@story.outlook(@world), @story.holes(@world), @story.looked(@world)].compact.join(" ") }
            next if @world[:services].empty?
            div(class: "actions") do
              press("/all/check", @world[:checking] ? "Looking…" : "Look now", kind: "button-text", disabled: @world[:checking])
              if @world[:paused]
                press("/all/resume_all", "Resume all updates")
              else
                press("/all/pause_all", "Pause all updates", kind: "button-text")
              end
            end
          end
        end

        # Nothing moves: one level rope from edge to edge.
        def calm
          div(class: "calm", id: "calm", aria_hidden: "true") { render Line.new(Rope.new(way: :level, at: :arrived, from: nil), size: :bare) }
        end

        def running
          section(class: "now", id: "now") do
            div(class: "now-line") { render Line.new(Rope.of_run(@run), size: :large, name: "now", label: @story.present(@run)) }
            p(class: "caption") { @story.caption(@run) }
            p do
              go("/runs/#{@run[:id]}", "Follow it live", kind: "button-main")
              if @after.any?
                span(class: "quiet then") { "Then #{Words.list(@after.map { it[:title] })}." }
              end
            end
          end
        end

        def empty
          section(class: "empty", id: "empty") do
            p { "One block in belay.yml is enough to begin with:" }
            pre(tabindex: "0") { code { "services:\n  recipes:\n    dir: /srv/recipes      # where its compose.yaml is\n    update: [app]          # the service that carries the version\n    data: [./data]         # everything it writes\n    check: { url: \"http://127.0.0.1:8000/\" }  # answers when it works\n" } }
            p(class: "quiet") { "Then restart the engine. Belay first practises on a copy, and touches nothing until you agree." }
          end
        end

        # What needs the owner comes first, then what moves by itself in the order of its date.
        def moves
          sorted = @moves.sort_by { [MOVES.index(it[:status]), it[:next][:slot] || "", it[:title]] }
          section(id: "moves", aria_label: "Coming updates") do
            ul(class: "moves") { sorted.each { move(it) } }
          end
        end

        def move(service)
          li(class: ["move", "move-#{service[:status]}"], id: "move-#{service[:id]}") do
            div(class: "move-name") do
              h2 { a(href: service_path(service)) { service[:title] } }
              if service[:error]
                p(class: "item-wrong") { "The last look did not work. Open it to see why." }
              else
                p(class: "quiet") { (service[:status] == "planned") ? extra(service) : @story.state(service) }
              end
              concern(service)
            end
            div(class: "move-line") { render Line.new(Rope.of_service(service), name: "move-line-#{service[:id]}") }
            p(class: "move-when") { date(service) }
            div(class: "move-button") { main_button(service) }
          end
        end

        # Quiet on purpose: a warning is a fact to know, and the plan does not change because of it.
        def concern(service)
          words = @story.concern(service) or return
          p(class: "concern") { words }
        end

        # For an update that needs nobody, what the service is says more than the plan.
        def extra(service)
          coming = service[:next]
          return "The same version, rebuilt by its publisher" if coming[:rebuild]
          coming[:major] ? "A major version" : service[:about].to_s
        end

        def date(service)
          return strong { "Stopped" } if @frame.halted && service[:status] == "planned"
          slot = service[:next][:slot]
          return strong { {"waiting" => "Waits for you", "held" => "On hold", "paused" => "Paused"}[service[:status]] } unless slot && service[:status] == "planned"
          strong { Words.capital(@words.day(slot)) }
          time_of(slot, @words.clock(slot))
        end

        def main_button(service)
          can = service[:can]
          return press(service_path(service, "resume"), "Resume") if service[:status] == "paused" && can.include?("resume")
          return unless can.include?("update")
          return go(service_path(service), "Decide", aria_label: "Decide about #{service[:title]}") if service[:status] == "waiting"
          label = (service[:status] == "held") ? "Try again" : "Update now"
          go(service_path(service, "update"), label, aria_label: "#{label}: #{service[:title]}")
        end

        def fresh
          section(id: "fresh") do
            h2 { "Not in Belay's care yet" }
            p(class: "quiet text") { "Before Belay looks after a service, it makes an update fail on purpose, on a copy. Only a service that comes back whole gets in." }
            ul(class: "list") do
              @fresh.each do |service|
                li(class: "item item-new", id: "item-#{service[:id]}") do
                  named(service, service[:setup_changed] ? @story.note(service) : service[:about])
                  span(class: "item-version") { service[:version] || "?" }
                  span(class: "item-button") { go(service_path(service, "adopt"), "Start the fire drill", aria_label: "Start the fire drill for #{service[:title]}") if service[:can].include?("adopt") }
                end
              end
            end
          end
        end

        def others
          section(id: "others") do
            h2 { @moves.any? ? "The others" : "Services" }
            groups.each do |group, services|
              h3(class: "group") { group } if group
              ul(class: "list") { services.each { item(it) } }
            end
          end
        end

        # Services without a group come first, and those that are only watched last.
        def groups
          watched, rest = @others.partition { it[:mode] == "watch" }
          none, named = rest.partition { it[:group].nil? }
          [[nil, none], *named.group_by { it[:group] }, ["Only watched", watched]].reject { |_, services| services.empty? }
        end

        def item(service)
          li(class: "item", id: "item-#{service[:id]}") do
            named(service)
            span(class: "item-version") { service[:version] || "?" }
            div(class: "item-notes") do
              span(class: ["item-note", ("item-wrong" if service[:error] || service[:status] == "unknown")]) { @story.note(service) }
              concern(service)
            end
          end
        end

        def named(service, about = service[:about])
          div(class: "item-name") do
            a(href: service_path(service)) { service[:title] }
            span(class: "quiet") { about } if about
          end
        end

        def history
          section(id: "history") do
            h2 { "What happened" }
            ol(class: "pasts") { @world[:history].first(RECENT).each { past(it) } }
            p { a(href: "/history") { "All of it" } } if @world[:history].size > RECENT
          end
        end
      end
    end
  end
end
