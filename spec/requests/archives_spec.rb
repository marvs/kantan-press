require "rails_helper"

# Category, tag and month archives show one page of posts at a time, as the home
# page and search do. The first half checks what the app hands to any theme,
# through a small theme that prints it. The second half checks the ERB views.
RSpec.describe "archive pages" do
  let(:themes_root) { Pathname.new(theme_tmpdir) }

  before do
    allow(Themes::Registry).to receive_messages(builtin_root: themes_root, uploaded_root: themes_root)
    allow(KantanPress::Config).to receive(:posts_per_page).and_return(2)
  end

  def create_posts
    terms = { categories: [ create(:category, name: "AI", slug: "ai") ], tags: [ create(:tag, name: "LLM", slug: "llm") ] }

    create(:post, title: "Oldest note", published_at: Time.utc(2016, 12, 1), **terms)
    create(:post, title: "Middle note", published_at: Time.utc(2016, 12, 2), **terms)
    create(:post, title: "Newest note", published_at: Time.utc(2016, 12, 3), **terms)
  end

  { "a category" => "/category/ai/", "a tag" => "/tag/llm/", "a month" => "/2016/12/" }.each do |name, path|
    describe "#{name} archive, through a theme" do
      before do
        write_theme(slug: "independent", parent: themes_root, templates: {
          "layout" => "canonical={{ page.canonical_url }}; {{ content_for_layout }}",
          "archive" => "{% for post in posts %}[{{ post.title }}]{% endfor %} of {{ archive.total_count }}; " \
                       "page {{ pagination.current_page }}/{{ pagination.total_pages }}; " \
                       "newer={{ pagination.previous_url }}; older={{ pagination.next_url }};"
        })
        create_posts
      end

      it "gets the newest posts first, and the address of the older ones" do
        get path

        expect(response.body).to include("[Newest note][Middle note] of 3;", "page 1/2;",
                                         "newer=;", "older=#{path}?page=2;")
      end

      # The way back is the archive's own address. ?page=1 would be a second
      # address for the same page.
      it "gets the rest on page two, and the way back" do
        get path, params: { page: 2 }

        expect(response.body).to include("[Oldest note] of 3;", "page 2/2;", "newer=#{path};", "older=;")
      end

      it "has one canonical address per page" do
        get path
        expect(response.body).to include("canonical=http://www.example.com#{path};")

        get path, params: { page: 2 }
        expect(response.body).to include("canonical=http://www.example.com#{path}?page=2;")
      end

      # An owner who raises "Posts per page" leaves links to pages that are gone.
      it "shows the last page for a number past the end" do
        [ "9", "9" * 30 ].each do |number|
          get path, params: { page: number }

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("[Oldest note] of 3;", "page 2/2;", "older=;",
                                           "canonical=http://www.example.com#{path}?page=2;")
        end
      end

      it "reads a page number that makes no sense as page one" do
        [ { page: "0" }, { page: "-3" }, { page: "two" }, { page: [ "2" ] } ].each do |params|
          get path, params: params

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("page 1/2;")
        end
      end
    end

    describe "#{name} archive, through the ERB views" do
      before { create_posts }

      it "links the older posts, and the way back" do
        get path

        expect(response.body).to include("Newest note", "Middle note", "Page 1 of 2", %(href="#{path}?page=2"))
        expect(response.body).not_to include("Oldest note")

        get path, params: { page: 2 }

        expect(response.body).to include("Oldest note", "Page 2 of 2")
        expect(Nokogiri::HTML(response.body).css(".pagination a").map { |link| link["href"] }).to eq([ path ])
      end
    end
  end

  describe "the home page and search, which share the same paging" do
    it "links back to page one by its own address" do
      create_posts

      get root_path, params: { page: 2 }
      expect(Nokogiri::HTML(response.body).css(".pagination a").map { |link| link["href"] }).to eq([ "/" ])

      get search_path, params: { q: "note", page: 2 }
      expect(Nokogiri::HTML(response.body).css(".pagination a").map { |link| link["href"] }).to eq([ "/search?q=note" ])
    end

    it "shows the last page for a number past the end" do
      create_posts

      [ root_path, search_path(q: "note") ].each do |path|
        get path, params: { page: 9 }

        expect(response.body).to include("Oldest note", "Page 2 of 2")
      end
    end

    it "stays on page one when there is nothing to list" do
      get root_path, params: { page: 9 }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Nothing published yet.")
    end

    it "reads a hand-made page[]=2 as page one" do
      create_posts

      [ root_path, search_path(q: "note") ].each do |path|
        get path, params: { page: [ "2" ] }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Page 1 of 2")
      end
    end
  end
end
