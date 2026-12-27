require "rails_helper"

# What post_autosave.js sends while an author types, and what the editor does
# with it the next time.
RSpec.describe "autosaves of a post" do
  let(:user) { create(:user) }
  let(:record) { create(:post, title: "Saved title", slug: "saved", content: "<p>Saved.</p>") }
  let(:token) { PostAutosave.new_token }

  def page = Nokogiri::HTML5(response.body)

  # What the editor on the screen says about its autosave, in the post form.
  def hidden_fields
    page.css("form[data-post-form] > [type=hidden]").to_h { |field| [ field["name"], field["value"].to_s ] }.slice("based_on", "autosave", "seen", "page_token")
  end

  # As the script sends it.
  def autosave(fields, post: record, page_token: "tab", headers: {}, **address)
    put admin_post_autosave_path(post_id: post&.id, page_token: page_token, **address), params: { post: fields },
        headers: { "Accept" => "application/json", **headers }
  end

  describe "signed out" do
    # A redirect would answer the script with the sign-in page, and "200 OK".
    it "tells the script, and leaves alone where a sign-in leads back to" do
      get edit_admin_post_path(record)
      autosave({ title: "Typed" })

      expect(response).to have_http_status(:unauthorized)
      expect(PostAutosave.count).to eq(0)

      sign_in(user)
      expect(response).to redirect_to(edit_admin_post_url(record))
    end

    it "sends the Discard button to sign in, and back to the editor" do
      delete admin_post_autosave_path(post_id: record.id), headers: { "Referer" => edit_admin_post_url(record) }
      expect(response).to redirect_to(new_session_path)

      sign_in(user)
      expect(response).to redirect_to(edit_admin_post_url(record))
    end
  end

  describe "when signed in" do
    before { sign_in(user) }

    describe "sending one" do
      it "keeps what was typed, and readers still see the saved post" do
        autosave({ title: "Typed title", content: "<p>Typed.</p>" }, based_on: record.updated_at.iso8601(6))

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq("kept" => true)
        expect(PostAutosave.sole).to have_attributes(user: user, post: record, based_on: record.updated_at,
                                                     fields: { "title" => "Typed title", "content" => "<p>Typed.</p>" })

        get "/saved/"
        expect(response.body).to include("Saved title", "<p>Saved.</p>")
        expect(response.body).not_to include("Typed")
      end

      it "says when nothing is left to keep" do
        autosave({ title: "Typed title" })
        autosave({ title: "Saved title" })

        expect(response.parsed_body).to eq("kept" => false)
        expect(PostAutosave.count).to eq(0)
      end

      it "keeps a new post under its token" do
        autosave({ title: "Brand new" }, post: nil, token: token)

        expect(PostAutosave.sole).to have_attributes(token: token, post: nil, fields: { "title" => "Brand new" })
        expect(Post.count).to eq(0)
      end

      # All of it comes again every few seconds, and the log would be full of it.
      it "writes the text to the database, not to the log" do
        autosave({ title: "Typed title", content: "<p>Typed.</p>", excerpt: "Typed excerpt" })

        expect(request.filtered_parameters["post"]).to eq("title" => "Typed title", "content" => "[FILTERED]", "excerpt" => "Typed excerpt")
        expect(PostAutosave.sole.fields["content"]).to eq("<p>Typed.</p>")
      end

      it "refuses what no page of the app sends" do
        autosave({ title: "Typed" }, post: nil)
        expect(response).to have_http_status(:bad_request)

        autosave({ title: "Typed" }, post: nil, token: "not a token")
        expect(response).to have_http_status(:unprocessable_content)

        autosave({}, token: nil)
        expect(response).to have_http_status(:bad_request)

        put admin_post_autosave_path(post_id: 999_999), params: { post: { title: "Typed" } }, headers: { "Accept" => "application/json" }
        expect(response).to have_http_status(:not_found)

        expect(PostAutosave.count).to eq(0)
      end

      it "refuses a request that did not come from the app" do
        ActionController::Base.allow_forgery_protection = true

        autosave({ title: "Typed" })

        expect(response).to have_http_status(:unprocessable_content)
        expect(PostAutosave.count).to eq(0)
      ensure
        ActionController::Base.allow_forgery_protection = false
      end
    end

    describe "discarding one" do
      # The address of the form behind the button on that page.
      def discard(path)
        get path
        delete page.at_css("#discard-autosave")["action"]
      end

      it "shows the saved post again" do
        create(:post_autosave, user: user, post: record, fields: { "title" => "Typed" })

        discard(edit_admin_post_path(record))
        expect(response).to redirect_to(edit_admin_post_path(record))
        follow_redirect!

        expect(page.at_css(".flash").text.strip).to eq("Changes discarded.")
        expect(page.at_css("#post_title").text.strip).to eq("Saved title")
      end

      it "leads to the list when there is no post to go back to" do
        create(:post_autosave, user: user, token: token)

        discard(new_admin_post_path(autosave: token))

        expect(response).to redirect_to(admin_posts_path)
        expect(flash[:notice]).to eq("Post discarded.")
        expect(PostAutosave.count).to eq(0)
      end

      # The author took everything back, so nothing is left to keep.
      it "answers the script without a page" do
        create(:post_autosave, user: user, post: record, page_token: "tab")

        delete admin_post_autosave_path(post_id: record.id, page_token: "tab"), headers: { "Accept" => "application/json" }

        expect(response).to have_http_status(:no_content)
        expect(PostAutosave.count).to eq(0)
        expect(flash).to be_empty
      end

      it "never takes another author's" do
        theirs = create(:post_autosave, user: create(:user), post: record, page_token: "tab")
        their_new = create(:post_autosave, user: theirs.user, token: token, page_token: "tab")

        delete admin_post_autosave_path(post_id: record.id, page_token: "tab")
        delete admin_post_autosave_path(token: token, page_token: "tab")

        expect(PostAutosave.all).to contain_exactly(theirs, their_new)
      end
    end

    describe "the editor of a post" do
      it "opens with what was typed, and changes nothing by that" do
        topic = create(:category, name: "Typed topic")
        image = create(:media_item, :stored)
        record.update!(categories: [ create(:category, name: "Saved topic") ])
        create(:post_autosave, user: user, post: record, fields: {
          "title" => "Typed title", "content" => "<p>Typed.</p>", "slug" => "typed", "excerpt" => "Typed excerpt", "status" => "draft",
          "post_type" => "page", "published_at" => "2026-05-20T09:30:00", "featured_media_item_id" => image.id.to_s,
          "category_ids" => [ "", topic.id.to_s ], "tag_names" => "Typed, Tags"
        })

        expect { get edit_admin_post_path(record) }.not_to change { [ Post.find(record.id).attributes, Post.find(record.id).category_ids ] }

        expect(page.at_css("#post_title").text.strip).to eq("Typed title")
        expect(page.at_css("#post_content").text.strip).to eq("<p>Typed.</p>")
        expect(page.at_css("#post_slug")["value"]).to eq("typed")
        expect(page.at_css("#post_excerpt").text.strip).to eq("Typed excerpt")
        expect(page.css("option[selected]").map { |option| option["value"] }).to eq(%w[draft page])
        expect(page.at_css("#post_published_at")["value"]).to start_with("2026-05-20T09:30")
        expect(page.css("[name='post[category_ids][]'][checked]").map { |box| box["value"] }).to eq([ topic.id.to_s ])
        expect(page.at_css("#post_tag_names")["value"]).to eq("Typed, Tags")
        expect(page.at_css("[name='post[featured_media_item_id]'][checked]")["value"]).to eq(image.id.to_s)

        # The bar is about the post that readers have.
        expect(page.at_css(".editor-bar .status").text).to start_with("Published")
      end

      it "shows the saved post to everyone else" do
        create(:post_autosave, user: create(:user), post: record, fields: { "title" => "Typed by someone else" })

        get edit_admin_post_path(record)

        expect(page.at_css("#post_title").text.strip).to eq("Saved title")
        expect(response.body).not_to include("Typed by someone else")
      end

      it "saves what was typed, and then keeps no copy of it" do
        create(:post_autosave, user: user, post: record, fields: { "title" => "Typed" })
        other = create(:post_autosave, user: user, post: create(:post))

        get edit_admin_post_path(record)
        patch admin_post_path(record), params: { post: { title: "Typed, and finished" }, **hidden_fields }

        expect(record.reload.title).to eq("Typed, and finished")
        expect(PostAutosave.all).to eq([ other ])
      end

      # The page shows what was typed, but closing the tab would lose it.
      it "keeps what was typed when the save is refused" do
        create(:post_autosave, user: user, post: record, fields: { "excerpt" => "From before" })

        get edit_admin_post_path(record)
        patch admin_post_path(record), params: { post: { title: "", content: "<p>A long evening's work.</p>" }, **hidden_fields }

        expect(response).to have_http_status(:unprocessable_content)
        expect(PostAutosave.sole.fields).to eq("title" => "", "content" => "<p>A long evening's work.</p>")
        expect(page.at_css("form[data-post-form]")["data-autosave-unkept"]).to be_nil
        expect(record.reload.title).to eq("Saved title")
      end

      it "keeps a page open on an older version from passing for the newest" do
        opened_at = record.updated_at
        travel 1.hour
        record.update!(title: "Saved in the other tab")

        patch admin_post_path(record), params: { post: { title: "", content: "<p>Typed.</p>" }, based_on: opened_at.iso8601(6) }

        expect(PostAutosave.sole).to be_outdated
      end
    end

    # Someone types on a laptop, goes on on a phone, and comes back to the laptop.
    # The page there has not seen what the phone wrote.
    describe "a page that is no longer the newest" do
      let(:newest) { { "title" => "Typed on the laptop, then on the phone" } }

      before do
        autosave({ title: "Typed on the laptop" }, page_token: "laptop")

        travel 1.minute
        get edit_admin_post_path(record)
        autosave(newest, page_token: "phone", **hidden_fields.slice("based_on", "seen").symbolize_keys)
        expect(response).to have_http_status(:ok)
        travel 1.minute
      end

      it "does not write over the newer autosave" do
        autosave({ title: "Typed on the laptop again" }, page_token: "laptop")

        expect(response).to have_http_status(:conflict)
        expect(PostAutosave.sole).to have_attributes(fields: newest, page_token: "phone")
      end

      it "does not take it away when everything there is taken back" do
        delete admin_post_autosave_path(post_id: record.id, page_token: "laptop"), headers: { "Accept" => "application/json" }

        expect(PostAutosave.sole.fields).to eq(newest)
      end

      # Discard asks about the changes on the screen. These are others.
      it "does not discard it, and says why it is still there" do
        delete admin_post_autosave_path(post_id: record.id, page_token: "laptop")

        expect(response).to redirect_to(edit_admin_post_path(record))
        expect(flash.to_h).to eq("alert" => "There are newer unsaved changes, from another tab or device.")
        expect(PostAutosave.sole.fields).to eq(newest)
      end

      it "saves its own text, and the editor then shows the newer one" do
        patch admin_post_path(record), params: { post: { title: "Saved on the laptop" }, page_token: "laptop", seen: "" }
        expect(record.reload.title).to eq("Saved on the laptop")

        follow_redirect!
        expect(page.at_css("#post_title").text.strip).to eq("Typed on the laptop, then on the phone")
        expect(page.at_css(".unsaved").text).to include("The post has changed since you started them.")
      end

      # The form shows it again, and nothing else has it. So the script is told to
      # take all of it for unsaved.
      it "does not write over it with a refused save either" do
        patch admin_post_path(record), params: { post: { title: "", content: "<p>Typed on the laptop.</p>" }, page_token: "laptop", seen: "" }

        expect(response).to have_http_status(:unprocessable_content)
        expect(PostAutosave.sole).to have_attributes(fields: newest, page_token: "phone")
        expect(page.at_css("#post_content").text.strip).to eq("<p>Typed on the laptop.</p>")
        expect(page.at_css("form[data-post-form]")["data-autosave-unkept"]).to eq("true")
        expect(hidden_fields).to include("seen" => "")
      end

      it "goes on once the newer one is saved" do
        patch admin_post_path(record), params: { post: { title: "Saved on the phone" }, page_token: "phone" }
        expect(PostAutosave.count).to eq(0)

        autosave({ title: "Typed on the laptop again" }, page_token: "laptop")

        expect(response).to have_http_status(:ok)
        expect(PostAutosave.sole.fields).to eq("title" => "Typed on the laptop again")
      end
    end

    # The Back button would show the page as it was stored, with the text from
    # before, and nothing on it would say that there is a newer one.
    it "is on pages that the browser does not store" do
      get edit_admin_post_path(record)
      expect(response.headers["Cache-Control"]).to include("no-store")

      get new_admin_post_path
      expect(response.headers["Cache-Control"]).to include("no-store")

      patch admin_post_path(record), params: { post: { title: "" } }
      expect(response.headers["Cache-Control"]).to include("no-store")
    end

    describe "the editor of a new post" do
      it "opens with what was typed, at the address of its autosave" do
        create(:post_autosave, user: user, token: token, fields: { "title" => "Brand new", "content" => "<p>First words.</p>" })

        get new_admin_post_path(autosave: token)

        expect(page.at_css("#post_title").text.strip).to eq("Brand new")
        expect(page.at_css("#post_content").text.strip).to eq("<p>First words.</p>")
        expect(page.at_css("form[data-post-form] [name=autosave]")["value"]).to eq(token)
      end

      it "starts empty otherwise, whatever the address says, with a token to use" do
        create(:post_autosave, user: create(:user), token: token, fields: { "title" => "Someone else's" })

        tokens = [ {}, {}, { autosave: token }, { autosave: "<b>" }, { autosave: { a: "b" } } ].map do |address|
          get new_admin_post_path(address)

          expect(response).to have_http_status(:ok)
          expect(page.at_css("#post_title").text.strip).to eq("")
          page.at_css("[name=autosave]")["value"]
        end

        expect(tokens).to all(match(PostAutosave::TOKEN))
        expect(tokens.uniq.size).to eq(5)
      end

      it "creates the post, and then keeps no copy of it" do
        create(:post_autosave, user: user, token: token, fields: { "title" => "Brand new" })
        other = create(:post_autosave, user: user, token: PostAutosave.new_token)

        get new_admin_post_path(autosave: token)
        post admin_posts_path, params: { post: { title: "Brand new" }, **hidden_fields }

        expect(Post.sole.title).to eq("Brand new")
        expect(PostAutosave.all).to eq([ other ])
      end

      it "keeps what was typed when it is refused, under the same token" do
        post admin_posts_path, params: { post: { title: "", content: "<p>First words.</p>" }, autosave: token }

        expect(response).to have_http_status(:unprocessable_content)
        expect(PostAutosave.sole).to have_attributes(token: token, fields: { "content" => "<p>First words.</p>" })
        expect(page.at_css("[name=autosave]")["value"]).to eq(token)
      end

      it "creates a post without a token too, as a page from before this did" do
        post admin_posts_path, params: { post: { title: "From an old page" } }
        expect(response).to redirect_to(edit_admin_post_path(Post.sole))

        post admin_posts_path, params: { post: { title: "" } }
        expect(response).to have_http_status(:unprocessable_content)
        expect(PostAutosave.count).to eq(0)
      end
    end

    describe "publishing from the list" do
      # The list would publish the older text, and the author might not notice.
      it "goes to the editor first when there are unsaved changes" do
        draft = create(:post, :draft, title: "Half an idea")
        create(:post_autosave, user: user, post: draft, fields: { "content" => "<p>The other half.</p>" })

        patch publish_admin_post_path(draft)

        expect(response).to redirect_to(edit_admin_post_path(draft))
        expect(flash[:alert]).to eq("“Half an idea” has unsaved changes. Save or discard them, then publish it.")
        expect(draft.reload).to be_draft
      end

      it "does not stop for someone else's unsaved changes" do
        draft = create(:post, :draft)
        create(:post_autosave, user: create(:user), post: draft)

        patch publish_admin_post_path(draft)

        expect(draft.reload).to be_published
      end
    end

    it "goes with the post when that is deleted" do
      create(:post_autosave, user: user, post: record)
      create(:post_autosave, user: create(:user), post: record)

      delete admin_post_path(record)

      expect(Post.count).to eq(0)
      expect(PostAutosave.count).to eq(0)
    end
  end
end
