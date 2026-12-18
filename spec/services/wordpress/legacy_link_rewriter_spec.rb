require "rails_helper"

RSpec.describe Wordpress::LegacyLinkRewriter do
  # Posts imported before the importer rewrote cross-links still name the old
  # domain in every link between them. After the blog moves, each of those
  # links is a cross-domain redirect.
  def linking_post(**attributes)
    create(:post, content: %(<p>See <a href="https://techandfi.com/about/">about</a>.</p>), **attributes)
  end

  it "finds the posts that link to the old site, and changes nothing by default" do
    linking = linking_post(slug: "linking")
    create(:post, slug: "plain")

    result = described_class.call(legacy_site_url: "https://techandfi.com")

    expect(result.checked).to eq(2)
    expect(result.changed.map(&:slug)).to eq([ "linking" ])
    expect(result.applied).to be(false)
    expect(linking.reload.content).to include('href="https://techandfi.com/about/"')
  end

  it "rewrites those posts when applied, and leaves the others untouched" do
    linking = linking_post
    plain = create(:post)
    plain_updated_at = plain.updated_at

    travel 1.minute do
      described_class.call(legacy_site_url: "https://techandfi.com", apply: true)
    end

    expect(linking.reload.content).to eq(%(<p>See <a href="/about/">about</a>.</p>))
    expect(plain.reload.updated_at).to eq(plain_updated_at)
  end

  # A draft is published later, with whatever links it has then.
  it "includes drafts" do
    draft = linking_post(status: :draft, published_at: nil)

    described_class.call(legacy_site_url: "https://techandfi.com", apply: true)

    expect(draft.reload.content).to include('href="/about/"')
  end

  # Half the site rewritten is harder to reason about than none of it.
  it "leaves every post as it was when one fails to save" do
    first = linking_post
    broken = linking_post
    broken.update_columns(title: "")

    expect {
      described_class.call(legacy_site_url: "https://techandfi.com", apply: true)
    }.to raise_error(ActiveRecord::RecordInvalid)

    expect(first.reload.content).to include('href="https://techandfi.com/about/"')
  end

  # Running it twice, or after a re-import, must be harmless.
  it "finds nothing left to change on a second run" do
    linking_post

    described_class.call(legacy_site_url: "https://techandfi.com", apply: true)
    result = described_class.call(legacy_site_url: "https://techandfi.com", apply: true)

    expect(result.changed).to be_empty
  end

  # The images were moved and queued for download when the post was imported.
  # Moving one now would point it at an object nobody fetched.
  it "leaves image URLs alone" do
    image = %(<img src="https://techandfi.com/wp-content/uploads/2026/05/a.png">)
    post = create(:post, content: image)

    result = described_class.call(legacy_site_url: "https://techandfi.com", apply: true)

    expect(result.changed).to be_empty
    expect(post.reload.content).to eq(image)
  end
end
