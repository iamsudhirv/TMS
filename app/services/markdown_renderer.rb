# Safe Markdown for comments and descriptions.
# Raw HTML in the input is never rendered, output goes through a tag/attribute allow-list, only http(s)/mailto links survive,
# bare web addresses become link chips and @username mentions are highlighted (but never inside links or code).
class MarkdownRenderer
  MAX_LENGTH = 20_000
  TAGS = %w[p br strong em del code pre ul ol li blockquote a h1 h2 h3 h4 h5 h6 hr].freeze
  ATTRIBUTES = %w[href title].freeze
  SAFE_SCHEMES = %w[http https mailto].freeze
  OPTIONS = { render: { hardbreaks: true, unsafe: false }, extension: { autolink: true, strikethrough: true } }.freeze

  def self.call(text) = new(text).call

  def initialize(text) = @text = text.to_s.first(MAX_LENGTH)

  def call
    return "".html_safe if @text.strip.empty?

    html = Commonmarker.to_html(@text, options: OPTIONS)
    html = Rails::HTML5::SafeListSanitizer.new.sanitize(html, tags: TAGS, attributes: ATTRIBUTES).to_s
    fragment = Nokogiri::HTML5.fragment(html)
    decorate_links(fragment)
    highlight_mentions(fragment)
    fragment.to_html.html_safe
  end

  private

  def decorate_links(fragment)
    fragment.css("a").each do |link|
      href = link["href"].to_s
      scheme = (URI.parse(href).scheme rescue nil).to_s.downcase
      unless SAFE_SCHEMES.include?(scheme)
        link.replace(link.children) # drop the link, keep its text
        next
      end
      autolink = link.text.strip == href
      link["class"] = autolink ? "link-chip" : "md-link"
      link["rel"] = "noopener noreferrer nofollow"
      link["target"] = "_blank" unless scheme == "mailto"
      link.content = link.text.truncate(70) if autolink
    end
  end

  def highlight_mentions(fragment)
    fragment.xpath(".//text()[not(ancestor::a) and not(ancestor::code) and not(ancestor::pre)]").each do |node|
      next unless node.text.match?(Comments::Mentions::PATTERN)

      marked = ERB::Util.h(node.text).gsub(Comments::Mentions::PATTERN) { %(<span class="mention">@#{Regexp.last_match(1)}</span>) }
      node.replace(Nokogiri::HTML5.fragment(marked))
    end
  end
end
