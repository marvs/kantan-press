require "rails_helper"

RSpec.describe KantanPress::PlainText do
  def text(html) = described_class.call(html)

  it "drops the block comments and the tags, and decodes entities" do
    html = <<~HTML
      <!-- wp:paragraph {"className":"image"} -->
      <p>All&#39;s well &amp; <em>good</em></p>
      <!-- /wp:paragraph -->
    HTML

    expect(text(html)).to eq("All's well & good")
  end

  # Gutenberg writes the items of a list, and the cells of a table, with nothing
  # between them. An excerpt read "StoicismEternal Fire".
  it "keeps the words of two blocks apart" do
    expect(text("<ul><li>Stoicism</li><li>Eternal Fire</li></ul><p>Then text</p>")).to eq("Stoicism Eternal Fire Then text")
    expect(text("One line<br>the next<br/>and<BR />more")).to eq("One line the next and more")
    expect(text("<table><tr><td>Rent</td><td>900</td></tr></table>")).to eq("Rent 900")
    expect(text("<h2>Why</h2><p>Because.</p>")).to eq("Why Because.")
  end

  it "does not split a word at a tag inside it, or put a space before a full stop" do
    expect(text("<p><strong>W</strong>ord, <a href=\"/x/\">tool calls</a>.</p>")).to eq("Word, tool calls.")
  end

  it "leaves markup that the author wrote as text" do
    expect(text("<pre><code>&lt;li&gt;one&lt;/li&gt;</code></pre>")).to eq("<li>one</li>")
  end

  it "gives an empty text for nothing" do
    expect(text(nil)).to eq("")
  end
end
