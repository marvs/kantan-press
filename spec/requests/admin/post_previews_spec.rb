require "rails_helper"

RSpec.describe "Admin::PostPreviews" do
  def preview(post_id: nil, **attributes)
    post admin_post_preview_path(post_id: post_id), params: { post: attributes }
  end

  let(:head) { response.body[%r{<head.*?</head>}m] }

  it "sends an anonymous visitor to sign in" do
    preview(title: "A post", content: "<p>Body.</p>")

    expect(response).to redirect_to(new_session_path)
  end

  shared_examples "a preview" do
    it "shows a post that was never saved" do
      expect { preview(title: "Brand new", content: "<p>First words.</p>", status: "draft", slug: "") }
        .not_to change(Post, :count)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Brand new", "<p>First words.</p>")
    end

    it "shows a draft's edits, which no public page can show" do
      draft = create(:post, :draft, title: "Saved title", content: "<p>Saved.</p>")

      preview(post_id: draft.id, title: "Edited title", content: "<p>Edited.</p>")

      expect(response.body).to include("Edited title", "<p>Edited.</p>")
      expect(response.body).not_to include("Saved title")
      expect(response.body).not_to include("<p>Saved.</p>")
    end

    it "leaves a published post as readers have it" do
      category = create(:category, name: "Kept")
      live = create(:post, slug: "live", content: "<p>Saved.</p>", categories: [ category ])

      preview(post_id: live.id, title: "Edited", content: "<p>Edited.</p>", category_ids: [ "" ])
      get "/live/"

      expect(response.body).to include("<p>Saved.</p>")
      expect(response.body).not_to include("<p>Edited.</p>")
      expect(live.reload.categories).to eq([ category ])
    end

    it "shows an image picked from the computer" do
      preview(title: "A post", content: "x", featured_image: Rack::Test::UploadedFile.new(
        StringIO.new(png_bytes), "image/png", original_filename: "hero.png"
      ))

      expect(response).to have_http_status(:ok)
      expect(MediaItem.count).to eq(0)
    end

    it "ends without the comments, and with no form to write one" do
      allow(KantanPress::Config).to receive(:comments_open?).and_return(true)
      live = create(:post)
      create(:comment, post: live, content: "A reader said this.")

      preview(post_id: live.id, title: live.title, content: live.content)

      expect(response.body).not_to include("A reader said this.")
      expect(response.body).not_to include('id="comments"')
      expect(response.body).not_to include("comment-dialog")
    end

    it "says Preview in the tab, and escapes the title there" do
      preview(title: "Cats <b> & dogs", content: "x")

      expect(head).to match(%r{<title>Preview: Cats &lt;b&gt; &amp; dogs - })
    end

    # Those describe a public page to a search engine or a link preview. This
    # page has no address of its own, and an unsaved image would repeat its
    # whole file in each of them.
    it "prints no canonical link, share image or structured data" do
      preview(title: "A post", content: "x", featured_media_item_id: create(:media_item, :stored).id)

      expect(head).not_to include('rel="canonical"')
      expect(head).not_to include("og:url")
      expect(head).not_to include("og:image")
      expect(response.body).not_to include("application/ld+json")
    end

    it "answers 404 for a post that does not exist" do
      preview(post_id: 0, title: "A post", content: "x")

      expect(response).to have_http_status(:not_found)
    end
  end

  context "when signed in" do
    before { sign_in }

    it_behaves_like "a preview"

    it "renders in the active theme, through the template for its type" do
      root = Pathname.new(theme_tmpdir)
      allow(Themes::Registry).to receive_messages(builtin_root: root, uploaded_root: root)
      write_theme(slug: "independent", parent: root,
                  templates: { "post" => "POST TEMPLATE {{ post.featured_image.url }}", "page" => "PAGE TEMPLATE" })

      preview(title: "About", content: "x", post_type: "page")
      expect(response.body).to include("PAGE TEMPLATE")

      preview(title: "A post", content: "x", post_type: "post", featured_image: Rack::Test::UploadedFile.new(
        StringIO.new(png_bytes), "image/png", original_filename: "hero.png"
      ))
      expect(response.body).to include("POST TEMPLATE data:image/png;base64,#{[ png_bytes ].pack("m0")}")
    end

    # A click into the address bar and Enter asks for this address with a GET.
    it "sends a GET to the posts list, since there is nothing to show" do
      get admin_post_preview_path

      expect(response).to redirect_to(admin_posts_path)
    end

    # Any other button leads back to the page it is on. That page is the editor
    # here, still open in its own tab, and a second one on the same post would
    # be a trap.
    it "leads to the posts list after a sign-in, not to a second editor" do
      record = create(:post)
      delete session_path

      post admin_post_preview_path, params: { post: { title: "Mine", content: "x" } },
                                    headers: { "Referer" => edit_admin_post_url(record) }
      expect(response).to redirect_to(new_session_path)
      sign_in

      expect(response).to redirect_to(admin_posts_url)
    end

    # The page answers with the HTML it was sent, on this site's origin. If
    # another site could submit it, that site could run a script as the admin.
    describe "with forgery protection on, as in production" do
      # In a before rather than an around: it has to start after sign_in, whose
      # own request carries no token.
      before { ActionController::Base.allow_forgery_protection = true }
      after { ActionController::Base.allow_forgery_protection = false }

      def form_token(path)
        get path
        Nokogiri::HTML5(response.body).at_css("#post_content").ancestors("form").first.at_css("[name=authenticity_token]")["value"]
      end

      it "refuses a request that did not come from the app" do
        preview(title: "A post", content: "<script>stolen()</script>")

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).not_to include("<script>stolen()")
      end

      # Rails ties a form's token to the form's own address by default, and the
      # button sends the same form to another one.
      it "accepts the post form's own token, on the edit page and the new-post page" do
        record = create(:post)

        [ edit_admin_post_path(record), new_admin_post_path ].each do |path|
          post admin_post_preview_path, params: { authenticity_token: form_token(path), post: { title: "Mine", content: "x" } }

          expect(response).to have_http_status(:ok), "the token from #{path} was refused"
        end
      end

      it "still accepts it for the save" do
        record = create(:post)

        patch admin_post_path(record), params: { authenticity_token: form_token(edit_admin_post_path(record)), post: { title: "Saved" } }

        expect(record.reload.title).to eq("Saved")
      end
    end

    describe "through the ERB views" do
      before do
        empty = Pathname.new(theme_tmpdir)
        allow(Themes::Registry).to receive_messages(builtin_root: empty, uploaded_root: empty)
      end

      it_behaves_like "a preview"

      it "uses the public layout, not the admin's" do
        preview(title: "A post", content: "x")

        expect(response.body).to include('<body class="site">')
        expect(response.body).not_to include("rail__nav")
      end
    end
  end
end
