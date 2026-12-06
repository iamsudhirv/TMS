require "rails_helper"

RSpec.describe MarkdownRenderer do
  def render(text) = described_class.call(text).to_s

  it "renders basic formatting" do
    html = render("**bold** _italic_ ~~gone~~ `code`\n\n- one\n- two\n\n1. first\n2. second\n\n> quoted")
    expect(html).to include("<strong>bold</strong>", "<em>italic</em>", "<del>gone</del>", "<code>code</code>", "<ul>", "<ol>", "<blockquote>")
  end

  it "keeps single line breaks like plain text did" do
    expect(render("line one\nline two")).to include("line one<br>", "line two")
  end

  it "never renders raw HTML, scripts or images" do
    html = render("<script>alert(1)</script> <img src=x onerror=alert(1)> ![alt](https://x.test/a.png) <b onclick=1>hi</b>")
    expect(html).not_to include("<script", "<img", "onerror", "onclick", "<b ")
  end

  it "drops unsafe links but keeps their text" do
    html = render("[click](javascript:alert(1)) and [data](data:text/html;base64,AAAA) and [ok](https://example.com)")
    expect(html).not_to include("javascript:", "data:text")
    expect(html).to include("click", "data", 'href="https://example.com"')
  end

  it "turns web addresses into link chips and markdown links into plain links, with safe rel/target" do
    html = render("See https://example.com/path?a=1&b=2 and [docs](https://docs.example.com)")
    expect(html).to include('class="link-chip"', 'href="https://example.com/path?a=1&amp;b=2"', 'class="md-link"', 'rel="noopener noreferrer nofollow"', 'target="_blank"')
  end

  it "does not open mail links in a new tab" do
    html = render("[mail me](mailto:a@example.com)")
    expect(html).to include('href="mailto:a@example.com"')
    expect(html).not_to include('target="_blank"')
  end

  it "shortens very long addresses" do
    html = render("https://example.com/#{'a' * 200}")
    expect(Nokogiri::HTML(html).at_css("a").text.length).to be <= 70
  end

  it "highlights @mentions but not inside links or code" do
    html = render("hi @dev1, `@code` and [@linked](https://example.com) and a@b.com")
    expect(html).to include('<span class="mention">@dev1</span>')
    expect(html).not_to include('<span class="mention">@code</span>', '<span class="mention">@linked</span>')
    expect(html.scan("mention").size).to eq(1)
  end

  it "caps very long input" do
    expect(render("a" * 50_000).length).to be < 25_000
  end

  it "handles blank input" do
    expect(render(nil)).to eq("")
    expect(render("   ")).to eq("")
  end
end
