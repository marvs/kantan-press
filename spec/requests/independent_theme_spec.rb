require "rails_helper"

# Exercises the theme that ships with the app, against the real files in
# themes/independent rather than a fixture.
RSpec.describe "the Independent theme" do
  let(:cover) do
    create(:media_item, :stored, key: "wp-content/uploads/2026/07/cover.jpg", alt_text: "A cover photo")
  end

  def create_post(**attributes)
    create(:post, { slug: "kantan-dev", title: "Kantan Dev", published_at: Time.utc(2026, 7, 30) }.merge(attributes))
  end

  def page = Nokogiri::HTML(response.body)

  def texts(selector) = page.css(selector).map { |element| element.text.squish }

  it "is the default theme, and is what an untouched install renders" do
    expect(Themes::Registry.default.slug).to eq("independent")
    expect(Theme.selection.bundle.name).to eq("Independent")
  end

  describe "search" do
    it "puts a field in the masthead, a plain GET form with a label" do
      create_post

      get root_path

      form = page.at_css(".site-header form.site-search")
      expect(form.to_h).to include("action" => "/search", "method" => "get", "role" => "search")
      expect(form.at_css("input")["name"]).to eq("q")
      expect(form.at_css("label")["for"]).to eq(form.at_css("input")["id"])
      expect(form.at_css("button")["aria-label"]).to eq("Search")
    end

    it "renders results, and keeps them out of the search index" do
      create_post(title: "Deploying with Kamal")

      get search_path(q: "kamal")

      expect(response).to have_http_status(:ok)
      expect(texts(".post-row .entry-title")).to eq([ "Deploying with Kamal" ])
      expect(texts(".page-count")).to eq([ "1 article found" ])
      expect(response.body).to include('<meta name="robots" content="noindex, follow">')
    end

    it "keeps what the reader typed in the field, escaped" do
      get search_path(q: %("kamal" <b>))

      expect(page.at_css(".site-search__field")["value"]).to eq(%("kamal" <b>))
      expect(response.body).not_to include(%("kamal" <b>))
    end

    it "groups the results by year, newest first" do
      create(:post, title: "Kamal again", published_at: Time.utc(2025, 3, 1))
      create(:post, title: "Kamal", published_at: Time.utc(2024, 3, 1))

      get search_path(q: "kamal")

      expect(texts(".year__label")).to eq(%w[2025 2024])
    end

    it "prompts rather than reporting nothing found before a search is run" do
      create_post(title: "Deploying with Kamal")

      get search_path

      expect(response.body).to include("Search the articles")
      expect(response.body).not_to include("Deploying with Kamal")
      expect(texts(".page-count")).to be_empty
    end

    it "says when nothing matched" do
      create_post(title: "Deploying with Kamal")

      get search_path(q: "gardening")

      expect(texts(".empty").first).to start_with("No articles match “gardening”.")
      expect(texts(".page-count")).to be_empty
    end
  end

  # The band above every page but the home page, which has the full masthead.
  describe "the bar above a page" do
    before do
      create_post(categories: [ create(:category, name: "AI", slug: "ai") ])
      create(:post, :page, slug: "about", title: "About <me>")
      create(:post, :page, slug: "book-recommendations", title: "Book Recommendations")
      create(:post, :page, slug: "privacy", title: "Privacy Policy")
    end

    it "is on every page but the home page" do
      get root_path
      expect(page.css(".site-bar")).to be_empty
      expect(texts("h1")).to eq([ "Kantan Press" ])

      [ "/kantan-dev/", "/about/", "/category/ai/", search_path ].each do |path|
        get path

        expect(page.at_css(".site-bar__title a")["href"]).to eq("/")
        expect(page.css("h1").size).to eq(1)
      end
    end

    it "links the pages, and leaves two of them to the footer" do
      get "/kantan-dev/"

      expect(texts(".site-bar__nav a")).to eq([ "About <me>", "" ])
      expect(texts(".site-footer nav a")).to eq([ "About <me>", "Book Recommendations", "Privacy Policy", "Feed" ])
      expect(response.body).not_to include("About <me>")
    end

    it "links search by its icon, except on the search page, which has the field" do
      get "/kantan-dev/"
      expect(page.at_css(".site-bar__search").to_h).to include("href" => "/search", "aria-label" => "Search")

      get search_path
      expect(page.css(".site-bar__search")).to be_empty
      expect(page.css(".page-band .site-search").size).to eq(1)
    end

    it "marks the page the reader is on" do
      get "/about/"
      expect(texts(".site-bar__nav [aria-current=page]")).to eq([ "About <me>" ])

      get "/kantan-dev/"
      expect(page.css(".site-bar__nav [aria-current]")).to be_empty
    end
  end

  describe "a post with a featured image" do
    before { create_post(featured_media_item: cover).categories << create(:category, name: "AI", slug: "ai") }

    it "puts the title and byline inside a full-width cover" do
      get "/kantan-dev/"

      expect(response.body).to include('<div class="post-cover">')
      expect(response.body).to include('src="/media/wp-content/uploads/2026/07/cover.jpg"')
      expect(response.body).to include('alt="A cover photo"')
      expect(response.body).to match(%r{<div class="cover-meta">.*<h1 class="entry-title">Kantan Dev</h1>}m)
      expect(response.body).to include('<div class="post-cover__scrim"></div>')
    end

    it "shows the byline the reference site shows" do
      get "/kantan-dev/"

      expect(texts(".cover-meta .entry-topics a")).to eq([ "AI" ])
      expect(page.at_css(".cover-meta .entry-topics a")["href"]).to eq("/category/ai/")
      expect(texts(".cover-meta .byline").first).to include("July 30, 2026")
    end

    # Imported posts have no author. A post written here does.
    it "names the author when the post has one" do
      get "/kantan-dev/"
      expect(texts(".byline > *").first).to eq("July 30, 2026")

      Post.find_by!(slug: "kantan-dev").update!(author: create(:user, display_name: "Marvs"))

      get "/kantan-dev/"
      expect(texts(".byline > *").first(2)).to eq([ "Marvs", "July 30, 2026" ])
    end

    it "loads the fade-on-scroll script and the stylesheet, both versioned" do
      get "/kantan-dev/"

      expect(response.body).to match(%r{/themes/independent/assets/theme\.css\?v=\w+})
      expect(response.body).to match(%r{<script src="/themes/independent/assets/theme\.js\?v=\w+" defer>})
    end

    it "emits the head metadata the ERB view used to" do
      get "/kantan-dev/"

      expect(response.body).to include("<title>Kantan Dev - Kantan Press</title>")
      # The tab gets the site name appended; the share card does not.
      expect(response.body).to include('<meta property="og:title" content="Kantan Dev">')
      expect(response.body).to include('<link rel="canonical" href="http://www.example.com/kantan-dev/">')
      expect(response.body).to include('<meta property="og:type" content="article">')
      expect(response.body).to include('<meta property="og:image" content="/media/wp-content/uploads/2026/07/cover.jpg">')
    end
  end

  describe "a post with no featured image" do
    it "puts the title on the band instead of an empty cover" do
      create_post

      get "/kantan-dev/"

      expect(response.body).not_to include('class="post-cover"')
      expect(texts("header.entry-header h1.entry-title")).to eq([ "Kantan Dev" ])
    end

    it "does the same for a page" do
      create(:post, :page, slug: "about", title: "About", categories: [ create(:category) ])

      get "/about/"

      expect(texts("header.entry-header h1.entry-title")).to eq([ "About" ])
      expect(page.css(".entry-topics, .byline")).to be_empty
    end
  end

  # theme.js fills the list. The template only decides whether there is one, so
  # the text does not move when the script runs. The suite runs no script.
  describe "the Sections list" do
    def body(*tags) = tags.map { |tag| "<#{tag} class=\"wp-block-heading\">Part</#{tag}><p>Text.</p>" }.join

    it "has a place beside a post with two headings of one level, whichever level" do
      %w[h2 h3 h4].each do |tag|
        create(:post, slug: "with-#{tag}", content: body(tag, tag))

        get "/with-#{tag}/"

        expect(page.css("main.post--sections .toc").size).to eq(1)
      end
    end

    it "has none when no level is used twice" do
      create_post(content: body("h2", "h3"))

      get "/kantan-dev/"

      expect(page.css(".post--sections, .toc")).to be_empty
    end

    it "stays hidden until the script has filled it" do
      create_post(content: body("h2", "h2"))

      get "/kantan-dev/"

      expect(page.at_css(".toc")).to have_attribute("hidden")
      expect(page.at_css(".toc")["aria-label"]).to eq("Sections")
      expect(texts(".toc summary")).to eq([ "Sections" ])
      expect(page.css(".toc li")).to be_empty
    end

    it "ends with the comments, when the post shows any" do
      post = create_post(content: body("h2", "h2"))
      create(:comment, post: post)

      get "/kantan-dev/"

      expect(page.at_css(".toc li:last-child a")["href"]).to eq("#comments")
      expect(texts(".byline a[href='#comments']")).to eq([ "1 comment" ])
    end

    it "leaves the comments out while there are none, though the post takes them" do
      allow(KantanPress::Config).to receive_messages(turnstile_site_key: "site-key", turnstile_secret_key: "secret-key")
      create_post(content: body("h2", "h2"))

      get "/kantan-dev/"

      expect(page.css(".toc").size).to eq(1)
      expect(page.css(".toc li")).to be_empty
      expect(texts("#comments .comments__empty")).to eq([ "No comments yet." ])
    end
  end

  describe "Keep reading" do
    it "offers two other posts under a post, with their dates" do
      create_post
      create(:post, title: "One", slug: "one", published_at: Time.utc(2026, 7, 1), featured_media_item: cover)
      create(:post, title: "Two", slug: "two", published_at: Time.utc(2026, 6, 1))
      create(:post, title: "Three", published_at: Time.utc(2026, 5, 1))

      get "/kantan-dev/"

      expect(texts(".keep-reading .entry-title")).to eq(%w[One Two])
      expect(texts(".keep-reading .entry-meta")).to eq([ "July 1, 2026", "June 1, 2026" ])
      expect(texts(".keep-reading .post-thumb")).to eq([ "", "Jun 1" ])
    end

    it "is left out when there is no other post, and on a page" do
      create_post
      get "/kantan-dev/"
      expect(page.css(".keep-reading")).to be_empty

      create(:post, :page, slug: "about", title: "About")
      get "/about/"
      expect(page.css(".keep-reading")).to be_empty
    end
  end

  describe "the word count setting" do
    before { create_post(content: "<!-- wp:paragraph -->\n<p>one two three four five</p>\n<!-- /wp:paragraph -->", featured_media_item: cover) }

    it "shows a delimited word count by default" do
      get "/kantan-dev/"

      expect(texts(".byline")).to eq([ "July 30, 2026 5 words" ])
    end

    it "hides it when the setting is switched off" do
      Theme.create!(slug: "independent", settings: { "show_word_count" => false })

      [ "/kantan-dev/", "/", "/2026/07/", search_path(q: "three") ].each do |path|
        get path

        expect(page.text).to include("Kantan Dev")
        expect(page.text).not_to match(/\d words/)
      end
    end

    it "shows one on the newest post and on archive rows too" do
      get root_path
      expect(texts(".post-lead .entry-meta")).to eq([ "July 30, 2026 5 words" ])

      get "/2026/07/"
      expect(texts(".post-row .entry-meta")).to eq([ "July 30 5 words" ])
    end
  end

  describe "the other settings" do
    it "drives the accent colour, cover height and body font from :root" do
      create_post
      Theme.create!(slug: "independent",
                    settings: { "accent_color" => "#101010", "cover_height" => "tall", "body_font" => "sans" })

      get "/kantan-dev/"

      expect(response.body).to include("--accent: #101010;")
      expect(response.body).to include("--cover-pad: 35vh;")
      expect(response.body).to include("--body-font: var(--sans);")
    end
  end

  describe "the home page" do
    def create_posts(count)
      count.times { |n| create(:post, title: "Post #{n + 1}", published_at: (n + 1).days.ago) }
    end

    it "gives the newest post a panel, the next four a card, and the rest a row" do
      create_posts(7)

      get root_path

      expect(texts(".post-lead .entry-title")).to eq([ "Post 1" ])
      expect(texts(".post-card .entry-title")).to eq([ "Post 2", "Post 3", "Post 4", "Post 5" ])
      expect(texts(".post-row .entry-title")).to eq([ "Post 6", "Post 7" ])
      expect(texts("h2.section-title")).to eq([ "Recent", "Earlier" ])
    end

    it "shows no empty section when there are few posts" do
      create_posts(1)
      get root_path
      expect(page.css(".post-lead").size).to eq(1)
      expect(texts("h2.section-title")).to be_empty

      create(:post, title: "Post 2", published_at: 9.days.ago)
      get root_path
      expect(texts(".post-card .entry-title")).to eq([ "Post 2" ])
      expect(texts("h2.section-title")).to eq([ "Recent" ])
    end

    it "does not repeat the newest post further down" do
      create(:post, slug: "newest", title: "The Newest One", published_at: 1.hour.ago)
      create(:post, title: "An Older One", published_at: 3.days.ago)

      get root_path

      expect(response.body.scan("The Newest One").size).to eq(1)
    end

    it "is rows from the top beyond page one, where nothing is the latest" do
      create_posts(12)

      get root_path(page: 2)

      expect(page.css(".post-lead, .post-card")).to be_empty
      expect(texts(".post-row .entry-title")).to eq([ "Post 11", "Post 12" ])
      expect(page.css(".site-header--overlap")).to be_empty
    end

    it "links the older posts, and back" do
      create_posts(12)

      get root_path
      expect(texts(".pagination")).to eq([ "Page 1 of 2 Older posts" ])
      expect(page.at_css(".pagination a")["href"]).to eq("/?page=2")

      get root_path(page: 2)
      expect(texts(".pagination")).to eq([ "Page 2 of 2 Newer posts" ])
      expect(page.at_css(".pagination a")["href"]).to eq("/")
    end

    it "names the newest post's topics in a sentence" do
      names = [ "AI", "Servers", "Web <b>" ]
      post = create_post(categories: [ create(:category, name: names[0], slug: "ai") ])

      get root_path
      expect(texts(".post-lead__eyebrow")).to eq([ "Latest, in AI" ])

      post.categories << create(:category, name: names[1])
      get root_path
      expect(texts(".post-lead__eyebrow")).to eq([ "Latest, in AI and Servers" ])

      post.categories << create(:category, name: names[2])
      get root_path
      expect(texts(".post-lead__eyebrow")).to eq([ "Latest, in AI, Servers and Web <b>" ])
      expect(response.body).not_to include("Web <b>")
    end

    it "leaves the picture out of the panel when the newest post has none" do
      create_post
      get root_path
      expect(page.css(".post-lead__image")).to be_empty

      Post.last.update!(featured_media_item: cover)
      get root_path
      expect(page.at_css(".post-lead__image img")["src"]).to eq("/media/wp-content/uploads/2026/07/cover.jpg")
    end

    it "shows the tagline, and the pages but not the two that only the footer links" do
      allow(KantanPress::Config).to receive(:site_description).and_return("Notes on code")
      create(:post, :page, slug: "about", title: "About")
      create(:post, :page, slug: "book-recommendations", title: "Book Recommendations")
      create(:post, :page, slug: "privacy-policy", title: "Privacy Policy")

      get root_path

      expect(texts(".site-header .site-description")).to eq([ "Notes on code" ])
      expect(texts(".site-nav a")).to eq([ "About", "Feed" ])
    end

    # The largest is what the blog is about, so it comes first, and the bar
    # under each one is its share of the largest.
    it "lists the topics by how much is in each, with a bar" do
      create_list(:post, 1, categories: [ create(:category, name: "Few", slug: "few") ])
      create_list(:post, 4, categories: [ create(:category, name: "Many", slug: "many") ])

      get root_path

      expect(texts(".topics a")).to eq([ "Many 4", "Few 1" ])
      expect(page.css(".topics a").map { |link| link["style"] }).to eq([ "--share: 100%", "--share: 25%" ])
      expect(page.css(".topics a").map { |link| link["href"] }).to eq([ "/category/many/", "/category/few/" ])
    end

    it "shows the most used tags, and no heading when there are none" do
      create_posts(2)
      get root_path
      expect(texts(".rail h2")).to be_empty

      9.times { |n| create(:post, tags: [ create(:tag, name: "Once #{n}") ]) }
      create_list(:post, 2, tags: [ create(:tag, name: "Often") ])
      get root_path

      expect(texts(".rail h2")).to eq([ "Tags" ])
      expect(texts(".tag-list a").first).to eq("Often")
      expect(texts(".tag-list a").size).to eq(8)
    end
  end

  # Every list uses the same picture box. A post with no cover gets its date in
  # it, so the row does not read as broken.
  describe "a post with no cover, in a list" do
    before do
      create(:post, title: "Newest", published_at: Time.utc(2026, 7, 30))
      create(:post, title: "Covered", published_at: Time.utc(2026, 5, 27), featured_media_item: cover)
      create(:post, title: "Bare", published_at: Time.utc(2026, 2, 8))
    end

    it "shows its date in the picture's place" do
      get root_path

      expect(page.css(".post-card .post-thumb").map { |box| [ box["class"], box.text.squish, box.css("img").size ] })
        .to eq([ [ "post-thumb", "", 1 ], [ "post-thumb post-thumb--dated", "Feb 8", 0 ] ])
    end

    # The title beside it goes to the same post, so a screen reader or a
    # keyboard meets one link per entry.
    it "keeps the picture box out of the way of the title's link" do
      get root_path

      expect(page.css(".post-thumb").map { |box| [ box["aria-hidden"], box["tabindex"] ] }.uniq).to eq([ [ "true", "-1" ] ])
    end
  end

  describe "the favicon" do
    before { favicon_root }

    it "links the shipped default until one is uploaded" do
      get root_path

      expect(response.body).to include('href="/icon.png"')
    end

    it "links an uploaded one through the theme" do
      install_favicon(extension: ".png")

      get root_path

      expect(response.body).to match(%r{href="/favicon\?v=\d+"})
      expect(response.body).not_to include('href="/icon.png"')
    end
  end

  describe "the rest of the site" do
    it "renders the index, a page and an archive" do
      create_post(title: "Kantan Dev")
      create(:post, :page, slug: "about", title: "About this blog")
      create(:category, name: "AI", slug: "ai")

      get root_path
      expect(response.body).to include("Kantan Dev", "Continue reading")

      get "/about/"
      expect(response.body).to include("About this blog")
      expect(response.body).not_to include("Continue reading")

      get "/category/ai/"
      expect(response.body).to include('<h1 class="page-title">AI</h1>', "Nothing published here yet.")
    end

    it "groups an archive by year and says how many articles it has" do
      ai = create(:category, name: "AI", slug: "ai")
      { "Third" => [ 2025, 3, 1 ], "Second" => [ 2024, 12, 31 ], "First" => [ 2024, 1, 1 ] }.each do |title, date|
        create(:post, title: title, published_at: Time.utc(*date), categories: [ ai ])
      end

      get "/category/ai/"

      expect(texts(".page-count")).to eq([ "3 articles" ])
      expect(page.css(".year").map { |year| [ year.at_css("h2").text, year.css(".entry-title").map { |t| t.text.squish } ] })
        .to eq([ [ "2025", [ "Third" ] ], [ "2024", %w[Second First] ] ])
    end

    # Its title is "January 2024" already.
    it "gives a month archive no year heading" do
      create(:post, title: "First", published_at: Time.utc(2024, 1, 1))

      get "/2024/01/"

      expect(texts("h1")).to eq([ "January 2024" ])
      expect(texts(".page-count")).to eq([ "1 article" ])
      expect(texts(".post-row .entry-title")).to eq([ "First" ])
      expect(page.css(".year__label")).to be_empty
    end

    it "marks the topic the reader is in" do
      create_post(categories: [ create(:category, name: "AI", slug: "ai"), create(:category, name: "Money", slug: "money") ])

      get "/category/ai/"

      expect(texts(".topics [aria-current=page]")).to eq([ "AI 1" ])
    end

    it "links the older posts of an archive" do
      create_list(:post, 11, categories: [ create(:category, name: "AI", slug: "ai") ])

      get "/category/ai/"

      expect(texts(".pagination")).to eq([ "Page 1 of 2 Older posts" ])
      expect(page.at_css(".pagination a")["href"]).to eq("/category/ai/?page=2")
      expect(texts(".page-count")).to eq([ "11 articles" ])
    end

    # Pieces of HTML opened in one turn of the year loop close in another.
    it "closes every element it opens" do
      ai = create(:category, name: "AI", slug: "ai")
      [ 2026, 2025, 2025, 2023 ].each { |year| create(:post, published_at: Time.utc(year, 1, 5), categories: [ ai ]) }
      create(:post, :page, slug: "about", title: "About")

      [ "/", "/category/ai/", "/2025/01/", search_path(q: "post"), search_path, "/about/", "/#{Post.type_post.first.slug}/" ].each do |path|
        get path

        errors = Nokogiri::HTML5(response.body, max_errors: 20).errors
        expect(errors.map(&:to_s)).to eq([]), "#{path}: #{errors.first}"
      end
    end

    # The archive heading is the one place a term's own name reaches a template.
    # It used to arrive as a plain Hash, which Liquid does not escape, so an
    # imported term name could put a script tag straight into the page.
    describe "a term whose name contains markup" do
      let(:hostile) { %(Bold <script>alert("x")</script>) }

      it "escapes it on a category archive" do
        category = create(:category, name: hostile, slug: "ai")
        create_post.categories << category

        get "/category/ai/"

        expect(response.body).not_to include(%(<script>alert("x")</script>))
        expect(response.body).to include("&lt;script&gt;")
      end

      it "escapes it on a tag archive" do
        tag = create(:tag, name: hostile, slug: "ai")
        create_post.tags << tag

        get "/tag/ai/"

        expect(response.body).not_to include(%(<script>alert("x")</script>))
        expect(response.body).to include("&lt;script&gt;")
      end

      it "escapes a category description too" do
        category = create(:category, name: "AI", slug: "ai", description: hostile)
        create_post.categories << category

        get "/category/ai/"

        expect(response.body).not_to include(%(<script>alert("x")</script>))
      end
    end

    # Each post and archive answers at one path, the one with the trailing slash,
    # and redirects from the other. A link without the slash would send every
    # crawler through that redirect. Something that built a link without the
    # routes would show up here.
    it "links posts and archives by their canonical path" do
      post = create_post
      post.categories << create(:category, name: "AI", slug: "ai")
      post.tags << create(:tag, name: "LLM", slug: "llm")

      hrefs = [ root_path, "/kantan-dev/", "/category/ai/" ].flat_map do |path|
        get path
        Nokogiri::HTML(response.body).css("a[href^='/']").map { |link| link["href"] }
      end
      paths = hrefs.map { |href| URI(href).path }
                   .reject { |path| path == "/" || path.start_with?("/search", "/feed", "/themes/") }

      expect(paths).to include("/kantan-dev/", "/category/ai/", "/tag/llm/")
      expect(paths).to all(end_with("/"))
    end

    it "renders imported block markup verbatim" do
      create_post(content: "<!-- wp:paragraph -->\n<p>Hi there.</p>\n<!-- /wp:paragraph -->")

      get "/kantan-dev/"

      expect(response.body).to include("<!-- wp:paragraph -->", "<p>Hi there.</p>")
    end
  end

  describe "its assets" do
    it "serves the stylesheet, the script and a font" do
      get "/themes/independent/assets/theme.css"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/css")

      get "/themes/independent/assets/theme.js"
      expect(response).to have_http_status(:ok)

      get "/themes/independent/assets/fonts/pt-serif-400-normal-latin.woff2"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("font/woff2")
    end

    it "serves its own screenshot to the themes page" do
      get "/themes/independent/screenshot"

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/svg+xml")
      expect(response.body).to include("<svg")
    end

    # The app renders the comment form, and any display value beats the browser's
    # own [hidden] rule.
    it "gives the comment form's wrapper no box, and leaves its button hidden without JavaScript" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to include(".comment-respond { display: contents; }")
      expect(response.body).to include(".comment-respond__open[hidden] { display: none; }")
    end

    # A var() the browser cannot compute would leave white text on no background.
    it "gives every colour mixed from the accent a plain value first" do
      get "/themes/independent/assets/theme.css"

      %w[band link ground rule].each do |name|
        expect(response.body).to match(/^  --#{name}: #\h{6};$[\s\S]*^    --#{name}: color-mix\(in oklab, var\(--accent\)/)
      end
    end

    # Support for the function is not support for every form of it. A browser that
    # passes an easier question than the value it then gets has no band at all.
    it "asks the browser about the very colour syntax it uses" do
      get "/themes/independent/assets/theme.css"

      blocks = response.body.scan(/^@supports \(color: (.+)\) \{\n  :root \{\n    --band: (.+);$/)

      expect(blocks.size).to eq(2)
      blocks.each { |question, value| expect(question).to eq(value.sub("var(--accent)", "red")) }
    end

    it "carries the WordPress block styles, or imported posts lose their layout" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to include(
        ".entry-content .wp-block-image",
        ".entry-content .wp-block-table",
        ".entry-content .wp-block-quote",
        ".entry-content .aligncenter",
        ".entry-content .alignwide"
      )
      expect(response.body).not_to include(".post-body")
    end

    it "self-hosts both font families rather than calling out to Google" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to include("font-family: 'PT Sans'", "font-family: 'PT Serif'")
      expect(response.body).to include("url(fonts/pt-sans-400-normal-latin.woff2)")
      expect(response.body).not_to include("fonts.googleapis.com", "fonts.gstatic.com")
    end

    # Wrong on the first cut: the body copy stayed at the small-screen size on
    # every viewport.
    it "steps the body copy up to the base size on wider screens" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to match(/@media \(min-width: 518px\)/)
      expect(response.body).to include(".entry-content { font-size: inherit; }")
    end

    # On html alone, Chrome also animates the way to a comment just posted.
    it "scrolls to a section from the list, unless the reader has asked for less motion" do
      get "/themes/independent/assets/theme.css"

      expect(response.body.scan(/^.*scroll-behavior: smooth.*$/)).to eq([ "html:has(.toc:hover) { scroll-behavior: smooth; }" ])
      expect(response.body).to match(/^@media \(prefers-reduced-motion: reduce\) \{[^@]*^  \* \{ scroll-behavior: auto !important; \}$/)
    end

    # Imported posts use h3 for their top-level sections. At the browser's
    # default 1.17em it stood barely 3px above the body copy.
    it "sizes an h3 in a post so a section break stands out from the body copy" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to include(".entry-content h3 { font-size: 1.35em; }")
    end

    it "keeps the reading column at 700px, however wide the screen is" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).to include("--measure: 700px;")
      expect(response.body).not_to include("1000px")
    end

    # An iPhone zooms the whole page in on a field with smaller text, and leaves it
    # zoomed in.
    it "gives the text in its fields at least 16px" do
      get "/themes/independent/assets/theme.css"

      [ /^\.site-search__field \{/, /^\.comment-form__field textarea \{/ ].each do |rule|
        expect(response.body[/#{rule}[^}]*\}/m]).to include("font-size: 1rem;")
      end
    end

    it "never uses a fixed background attachment, which is broken on iOS" do
      get "/themes/independent/assets/theme.css"

      expect(response.body).not_to include("background-attachment: fixed")
    end
  end
end
