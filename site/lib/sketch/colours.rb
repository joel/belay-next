# frozen_string_literal: true

module Sketch
  # Colours that mean something, each with a second sign for people who do not see the difference: a start has no arrow into
  # it, a question ends with "?", what is left alone has a dashed edge, and a good end has a tick.
  # From docs/research/design.md, section 6.
  module Colours
    LIGHT = {
      paper: "#ffffff", ink: "#1e1e1e", grey: "#6b7280", frame: "#9aa3af",
      start: "#d0e2ff", "start-edge": "#2f5fc4", ask: "#fff3bf", "ask-edge": "#c47a00", leave: "#d5f5ec", "leave-edge": "#1f8577",
      owner: "#ffe0c7", "owner-edge": "#cc5a14", good: "#bfebb9", "good-edge": "#2b7a3a"
    }.freeze
    DARK = {
      paper: "#1c2635", ink: "#edf1f6", grey: "#a9b7ca", frame: "#66758c",
      start: "#1f3d6e", "start-edge": "#8db4ff", ask: "#4a3a0c", "ask-edge": "#f5be4a", leave: "#163f3a", "leave-edge": "#7fd8c8",
      owner: "#542e17", "owner-edge": "#ffa873", good: "#1d4a27", "good-edge": "#86d98f"
    }.freeze

    module_function

    def names(colours) = colours.map { |name, colour| "--sk-#{name}:#{colour}" }.join(";")

    # For a file that stands alone, and follows the system.
    def alone = ".sketch{#{names(LIGHT)}}@media(prefers-color-scheme:dark){.sketch{#{names(DARK)}}}"

    # For a page that decides itself which look it has.
    def inside = ".sketch{#{names(LIGHT.to_h { |name, colour| [name, "light-dark(#{colour},#{DARK.fetch(name)})"] })}}"

    def strokes
      kinds = (Description::KINDS - %i[step note]).map do |kind|
        ".sk-#{kind} .sk-fill{fill:var(--sk-#{kind})}.sk-#{kind} .sk-edge{stroke:var(--sk-#{kind}-edge)}"
      end
      <<~CSS.lines(chomp: true).join + kinds.join
        .sketch{font-family:Excalifont,"Comic Sans MS",cursive;font-size:#{Plan::TEXT}px}
        .sk-paper{fill:var(--sk-paper)}
        .sketch text{fill:var(--sk-ink);text-anchor:middle}
        .sketch .sk-title{font-size:#{Plan::TITLE}px;text-anchor:start}
        .sketch .sk-subtitle{fill:var(--sk-grey);text-anchor:start}
        .sk-frame text{fill:var(--sk-grey)}
        .sk-frame path{fill:none;stroke:var(--sk-frame);stroke-width:1.5}
        .sketch .sk-word{text-anchor:start}
        .sketch .sk-note text{fill:var(--sk-grey);text-anchor:start}
        .sk-edge,.sk-arrow{fill:none;stroke:var(--sk-ink);stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
        .sk-arrow{stroke-width:2.8}
        .sketch .sk-tick{stroke:var(--sk-ink);stroke-width:2.4}
        .sk-leave .sk-edge{stroke-width:2.2;stroke-dasharray:8 7}
      CSS
    end
  end
end
