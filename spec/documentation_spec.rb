# frozen_string_literal: true

# A guide that is wrong is worse than none. So its settings are loaded, its commands are looked up, and its links are followed.
RSpec.describe "What we tell people" do
  root = Belay::ROOT
  pages = %w[README.md CHANGELOG.md SECURITY.md CONTRIBUTING.md docs/settings.md].map { "#{root}/#{it}" } + Dir["#{root}/docs/guide/*.md"]
  commands = Belay::CLI::HELP.scan(/^\s+belay ([a-z-]+)/).flatten + %w[help version rollback]
  heading = ->(line) { line.delete_prefix("#").sub(/\A#*\s*/, "").strip.downcase.gsub(/[^\p{Alnum} _-]/, "").tr(" ", "-") }

  it "installs the version that is being released, wherever a command names one" do
    named = (pages - ["#{root}/CHANGELOG.md"]).flat_map { File.read(it).scan(%r{(?:belay-next:|/v|install\.sh |/belay-|gh attestation verify belay-)(\d+\.\d+\.\d+)\b}) }
    expect(named.flatten.uniq).to eq [Belay::ReleaseInfo::VERSION]
  end

  pages.each do |path|
    text = File.read(path)

    describe path.delete_prefix("#{root}/") do
      # A block for another file says so in its first line, such as "# docker-compose.override.yml".
      text.scan(/^```yaml\n(.*?)^```/m).flatten.grep_v(/\A# \S+\.ya?ml$/).each do |block|
        it "shows settings that work: #{block.lines.first(2).map(&:strip).join(" ")}" do
          expect { Belay::Settings.parse(block) }.not_to raise_error
        end
      end

      it "names only commands that exist" do
        code = text.scan(/^```(?:sh|console)\n(.*?)^```/m).flatten.flat_map { it.scan(/(?:^(?:\$ |sudo )?|engine |belay-web |sudo |1\.0\.0 |&& |bin\/)belay ([a-z-]+)/) }
        said = text.scan(/`(?:sudo )?belay ([a-z-]+)[^`]*`/)
        expect((code + said).flatten.uniq - commands).to be_empty
      end

      it "has links that lead somewhere" do
        links = text.gsub(/^```.*?^```/m, "").scan(/(?<!!)\[[^\]]*\]\(([^)\s]+)\)/).flatten.grep_v(/\Ahttps?:/)
        lost = links.reject do |link|
          file, anchor = link.split("#", 2)
          target = file.empty? ? path : File.expand_path(file, File.dirname(path))
          next false unless File.exist?(target)
          anchor.nil? || File.readlines(target).grep(/\A#+ /).map(&heading).include?(anchor)
        end
        expect(lost).to be_empty
      end
    end
  end
end
