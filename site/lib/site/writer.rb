# frozen_string_literal: true

require "kramdown"

module Site
  # Turns a read Markdown file into HTML: links that lead somewhere, headings one can link to, code with colours, tables that a
  # phone can show, and pictures for both looks.
  class Writer < Kramdown::Converter::Html
    def self.write(tree, source:, links:, pictures:)
      new(tree, Kramdown::Options.merge(Document::OPTIONS)).tap { it.prepare(source, links, pictures) }.write(tree)
    end

    def prepare(source, links, pictures) = (@source, @links, @pictures, @mistakes = source, links, pictures, [])

    def write(tree)
      html = convert(tree)
      raise Mistakes, @mistakes if @mistakes.any?
      html
    end

    def convert_a(el, indent)
      name = el.children.one? && %i[text codespan].include?(el.children.first.type) && el.children.first.value
      title = @links.title(el.attr["href"], from: @source) if name.to_s.match?(/\A[\w.\/-]+\.md\z/)
      el.children = [Kramdown::Element.new(:text, title.delete("`"))] if title
      el.attr["href"] = resolved(el.attr["href"])
      super
    end

    def convert_header(el, _indent)
      level, id = el.options[:level], el.attr["id"]
      %(<h#{level} id="#{id}">#{inner(el, 0)} <a class="anchor" href="##{id}" aria-label="Link to this part">#</a></h#{level}>\n)
    end

    # A picture that stands alone is a figure, and not a word in a paragraph.
    def convert_p(el, indent)
      alone = el.children.reject { it.type == :text && it.value.strip.empty? }
      return super unless alone.size == 1 && alone.first.type == :img
      picture(alone.first)
    end

    def convert_img(el, _indent) = picture(el)

    # Long names may break where a reader would break them, and an option such as --yes never.
    def convert_codespan(el, _indent)
      text = escape_html(el.value).gsub(/(?<=\s)--?[\w-]+/) { %(<span class="option">#{it}</span>) }
      "<code>#{text.gsub(%r{(?<=\w[_./:(]|\w::)(?=\w)}, "<wbr>")}</code>"
    end

    def convert_codeblock(el, _indent) = Code.new(el.value, el.options[:lang]).html

    def convert_table(el, _indent)
      head_part, body_parts = el.children.partition { it.type == :thead }
      names = head_part.flat_map(&:children).flat_map(&:children).map { inner(it, 0).strip }
      rows = body_parts.flat_map(&:children)
      head = (names.any? { !it.empty? }) ? "<thead><tr>#{names.map { "<th scope=\"col\">#{it}</th>" }.join}</tr></thead>" : ""
      body = rows.map { table_row(it, names) }.join("\n")
      wide = rows.any? { it.children.size > 2 }
      %(<div class="table#{" table-wide" if wide}"><table>#{head}<tbody>\n#{body}\n</tbody></table></div>\n)
    end

    private

    # On a phone each row stands for itself, and then a cell has to say which column it is.
    def table_row(row, names)
      cells = row.children.each_with_index.map do |cell, i|
        name = names[i].to_s.gsub(/<[^>]+>/, "")
        label = %( data-name="#{name.gsub('"', "&quot;")}") if i.positive? && !name.empty?
        "<td#{label}>#{inner(cell, 0)}</td>"
      end
      "<tr>#{cells.join}</tr>"
    end

    def picture(el)
      return "" unless complete?(el)
      @pictures.figure(@links.repository_path(el.attr["src"], @source), el.attr["alt"])
    rescue Mistakes => e
      @mistakes.concat(e.list)
      ""
    end

    def complete?(el)
      found = @links.repository_path(el.attr["src"], @source)
      @mistakes << "#{@source} shows #{el.attr["src"]}, which does not exist" unless found
      @mistakes << "#{@source}: the picture #{el.attr["src"]} has no text for people who cannot see it" if el.attr["alt"].to_s.strip.empty?
      found && !el.attr["alt"].to_s.strip.empty?
    end

    def resolved(link)
      @links.resolve(link, from: @source)
    rescue Mistakes => e
      @mistakes.concat(e.list)
      link
    end
  end
end
