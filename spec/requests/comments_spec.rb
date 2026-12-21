require "rails_helper"

RSpec.describe "reader comments" do
  let!(:post_record) { create(:post, slug: "hello", title: "Hello") }
  let(:turnstile_script) { "https://challenges.cloudflare.com/turnstile/v0/api.js" }
  let(:valid_params) { { comment: { author_name: "Ana", content: "Great write-up." }, "cf-turnstile-response" => "tok" } }

  # Comments are closed in every example unless the example opens them: see
  # rails_helper.
  def open_comments
    allow(KantanPress::Config).to receive_messages(turnstile_site_key: "test-site-key",
                                                   turnstile_secret_key: "test-secret")
  end

  def turnstile_says(answer)
    allow(Comments::TurnstileVerifier).to receive(:call).and_return(answer)
  end

  def form_html = response.body[%r{<form[^>]*class="comment-form".*?</form>}m].to_s
  def dialog_html = response.body[%r{<dialog[^>]*id="comment-dialog".*?</dialog>}m].to_s
  def dialog_tag = response.body[%r{<dialog[^>]*id="comment-dialog"[^>]*>}].to_s
  def parent_field = form_html[%r{<input[^>]*name="comment\[parent_id\]"[^>]*>}].to_s

  def comments_header = response.body[%r{<header class="comments__header">.*?</header>}m].to_s

  # The same markup under the Independent theme and under the ERB views.
  shared_examples "the comments section" do
    it "puts the count and the Leave a comment button in one header" do
      create(:comment, post: post_record)

      get "/hello/"

      expect(comments_header).to include("1 comment", 'class="comment-respond__open"')
      expect(response.body).not_to include("No comments yet.")
    end

    it "says so when there are no comments yet" do
      get "/hello/"

      expect(comments_header).to include(">Comments<", 'class="comment-respond__open"')
      expect(response.body).to include("No comments yet.")
    end

    it "gives each comment an avatar in a colour taken from its name" do
      comment = create(:comment, post: post_record, author_name: "Ana Souza")
      avatar = Comments::Avatar.call("Ana Souza")

      get "/hello/"

      expect(response.body).to match(
        %r{id="comment-#{comment.id}".*?<span class="comment__avatar" style="--hue: #{avatar.hue}" aria-hidden="true">AS</span>}m
      )
    end

    # The URL came from an import. A javascript: href would run on a click.
    it "links a commenter's name only to an http or https address" do
      create(:comment, post: post_record, author_name: "Safe", author_url: "https://example.com/safe")
      create(:comment, post: post_record, author_name: "Sneaky", author_url: "javascript:alert(1)")

      get "/hello/"

      expect(response.body).to match(%r{<a[^>]*href="https://example.com/safe"[^>]*>Safe</a>})
      expect(response.body).to include("Sneaky")
      expect(response.body).not_to include("javascript:alert")
    end

    it "marks a reply, so it hangs off the thread line" do
      first = create(:comment, post: post_record, published_at: 2.hours.ago)
      reply = create(:comment, post: post_record, parent: first, published_at: 1.hour.ago)

      get "/hello/"

      expect(response.body).to match(%r{class="comment is-reply" id="comment-#{reply.id}"})
      expect(response.body).to match(%r{class="comment" id="comment-#{first.id}"})
    end

    # The Trash takes a comment with its replies, approved or not.
    it "leaves out a trashed comment and its replies, and does not count them" do
      kept = create(:comment, post: post_record, content: "Still shown")
      trashed = create(:comment, post: post_record, content: "Binned words")
      create(:comment, post: post_record, parent: trashed, content: "Binned reply")
      Comments::Trash.call(trashed)

      get "/hello/"

      expect(response.body).to include("Still shown")
      expect(response.body).not_to include("Binned words", "Binned reply")
      expect(comments_header).to include("1 comment<")
      expect(reply_names.keys).to eq([ kept.id.to_s ])
    end
  end

  # The ids and names the dialog's script reads, parsed back from the page.
  def reply_names
    json = response.body[%r{<script type="application/json" id="comment-names">(.*?)</script>}m, 1]
    JSON.parse(json.to_s)
  end

  describe "the form on a post" do
    it "is not there while the Turnstile keys are missing" do
      post_record

      get "/hello/"

      expect(response.body).not_to include("comment-form", turnstile_script)
      expect(response.body).not_to include('id="comments"')
    end

    describe "with comments open" do
      before { open_comments }

      it_behaves_like "the comments section"

      it "has a Name field, a Comment field and the Turnstile widget" do
        post_record

        get "/hello/"

        expect(form_html).to include('action="/hello/comments"', 'name="comment[author_name]"',
                                     'name="comment[content]"', 'data-sitekey="test-site-key"')
        expect(response.body.scan(turnstile_script).size).to eq(1)
      end

      it "shows on a post with no comments yet" do
        post_record

        get "/hello/"

        expect(response.body).to include('id="respond"')
      end

      # The script removes hidden from the button. Without JavaScript there is
      # no Turnstile token, so the note says why there is no button.
      it "puts the form in a dialog that a hidden button opens" do
        post_record

        get "/hello/"

        expect(response.body).to match(%r{<button[^>]*class="comment-respond__open"[^>]*hidden[^>]*>Leave a comment</button>})
        expect(dialog_html).to include('class="comment-form"', "Leave a comment", 'aria-label="Close"', "Cancel")
        expect(response.body).to include("<noscript>", "Turn on JavaScript to leave a comment.")
        expect(dialog_tag).not_to include("data-open-on-load", "aria-describedby")
      end

      it "is not on a page" do
        create(:post, :page, slug: "about")

        get "/about/"

        expect(response.body).not_to include("comment-form", turnstile_script)
      end

      it "gives each shown comment a Reply link that search engines do not follow" do
        comment = create(:comment, post: post_record, author_name: "Ana")

        get "/hello/"

        expect(response.body).to include(%(id="comment-#{comment.id}"))
        expect(response.body).to match(%r{<a[^>]*href="/hello/\?replytocom=#{comment.id}#comment-#{comment.id}"[^>]*rel="nofollow"})
      end

      it "answers a comment when the Reply link is followed" do
        comment = create(:comment, post: post_record, author_name: "Ana")

        get "/hello/?replytocom=#{comment.id}"

        expect(dialog_html).to include("Reply to Ana")
        expect(parent_field).to include(%(value="#{comment.id}"))
        expect(dialog_tag).to include("data-open-on-load")
      end

      it "ignores a Reply link to a held comment" do
        held = create(:comment, post: post_record, approved: false)

        get "/hello/?replytocom=#{held.id}"

        expect(dialog_html).to include("Leave a comment")
        expect(dialog_html).not_to include("Reply to")
        expect(parent_field).not_to include("value=")
        expect(dialog_tag).not_to include("data-open-on-load")
      end

      it "ignores a Reply link to a trashed comment" do
        trashed = create(:comment, post: post_record, trashed_at: 1.minute.ago)

        get "/hello/?replytocom=#{trashed.id}"

        expect(dialog_html).not_to include("Reply to")
        expect(parent_field).not_to include("value=")
        expect(dialog_tag).not_to include("data-open-on-load")
      end

      it "gives the dialog the names of the shown comments, for its Reply title" do
        shown = create(:comment, post: post_record, author_name: "Ana")
        nameless = create(:comment, post: post_record, author_name: "")
        held = create(:comment, post: post_record, author_name: "Held", approved: false)

        get "/hello/"

        expect(reply_names).to eq(shown.id.to_s => "Ana", nameless.id.to_s => "Anonymous")
        expect(reply_names).not_to have_key(held.id.to_s)
      end

      # The names sit inside a <script> element, so a name must not be able to
      # close it.
      it "escapes a name in the names list" do
        comment = create(:comment, post: post_record, author_name: "</script><script>alert(1)</script>")

        get "/hello/"

        # Every </script> on the page closes a <script> the page opened.
        expect(response.body.scan("</script>").size).to eq(response.body.scan(/<script\b/).size)
        expect(reply_names[comment.id.to_s]).to eq("</script><script>alert(1)</script>")
      end
    end

    it "shows no Reply links while comments are closed" do
      create(:comment, post: post_record)

      get "/hello/"

      expect(response.body).not_to include("replytocom")
    end

    it "lists each reply straight after the comment it answers" do
      first = create(:comment, post: post_record, content: "First comment", published_at: 3.hours.ago)
      create(:comment, post: post_record, content: "Second comment", published_at: 2.hours.ago)
      create(:comment, post: post_record, content: "Reply to first", published_at: 1.hour.ago, parent: first)

      get "/hello/"

      body = response.body
      expect(body.index("First comment")).to be < body.index("Reply to first")
      expect(body.index("Reply to first")).to be < body.index("Second comment")
    end
  end

  describe "POST /:slug/comments" do
    before do
      open_comments
      turnstile_says(true)
    end

    it "holds the comment and tells the reader it waits for approval" do
      expect { post "/hello/comments", params: valid_params }.to change(Comment, :count).by(1)

      expect(Comment.last).to have_attributes(author_name: "Ana", content: "Great write-up.", approved: false)
      expect(response).to redirect_to("/hello/#comment-notice")

      follow_redirect!
      expect(response.body).to match(%r{id="comment-notice"[^>]*>Thanks. Your comment will appear after the author approves it.<})
      expect(response.body).not_to include("Great write-up.")
    end

    # The banner sits beside the button, not in the dialog, which stays shut.
    it "shows the banner outside the dialog" do
      post "/hello/comments", params: valid_params
      follow_redirect!

      expect(response.body).to include('id="comment-notice"')
      expect(dialog_html).not_to include("comment-notice")
      expect(dialog_tag).not_to include("data-open-on-load")
    end

    it "shows the comment at once when the admin turned that on" do
      SiteSetting.set(:publish_new_comments, "1")

      post "/hello/comments", params: valid_params

      expect(response).to redirect_to("/hello/#comment-#{Comment.last.id}")
      follow_redirect!
      expect(response.body).to include("Great write-up.", "Your comment is posted")
    end

    it "saves a reply to a shown comment" do
      parent = create(:comment, post: post_record)

      post "/hello/comments", params: valid_params.deep_merge(comment: { parent_id: parent.id })

      expect(Comment.last.parent).to eq(parent)
    end

    # The admin trashed the comment while the reader typed. The reply still
    # saves, as a comment of its own, and does not go into the Trash with it.
    it "saves a reply to a trashed comment as a top-level comment" do
      parent = create(:comment, post: post_record, trashed_at: 1.minute.ago)

      post "/hello/comments", params: valid_params.deep_merge(comment: { parent_id: parent.id })

      expect(Comment.last).to have_attributes(parent_id: nil, trashed_at: nil)
    end

    describe "when the comment is refused" do
      it "shows the post again with what the reader typed and why" do
        post "/hello/comments", params: { comment: { author_name: "", content: "Keep this text" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("Hello")
        expect(dialog_html).to include("Name can&#39;t be blank")
        expect(form_html).to include("Keep this text")
        expect(dialog_tag).to include("data-open-on-load")
        # Read out with the dialog's title, so a screen reader says why.
        expect(dialog_tag).to include('aria-describedby="comment-dialog-errors"')
        expect(dialog_html).to include('id="comment-dialog-errors"')
        expect(Comment.count).to eq(0)
      end

      it "saves nothing when Turnstile refuses the token" do
        turnstile_says(false)

        expect { post "/hello/comments", params: valid_params }.not_to change(Comment, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("not a robot")
        expect(form_html).to include("Great write-up.")
      end

      it "keeps the reply when the form comes back" do
        parent = create(:comment, post: post_record, author_name: "Ana")

        post "/hello/comments", params: { comment: { author_name: "", content: "x", parent_id: parent.id } }

        expect(dialog_html).to include("Reply to Ana")
        expect(parent_field).to include(%(value="#{parent.id}"))
      end

      it "escapes what the reader typed" do
        post "/hello/comments", params: { comment: { author_name: "", content: "<script>alert(1)</script>" } }

        expect(response.body).not_to include("<script>alert(1)</script>")
        expect(form_html).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      end

      # A hand-made POST: the comment field as a string, not a hash.
      it "answers 422, not 500, to a malformed form" do
        post "/hello/comments", params: { comment: "nonsense" }

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    describe "answers 404" do
      it "for a page" do
        create(:post, :page, slug: "about")

        post "/about/comments", params: valid_params

        expect(response).to have_http_status(:not_found)
      end

      it "for a draft" do
        create(:post, :draft, slug: "draft")

        post "/draft/comments", params: valid_params

        expect(response).to have_http_status(:not_found)
      end

      it "for a post that does not exist" do
        post "/nope/comments", params: valid_params

        expect(response).to have_http_status(:not_found)
      end

      it "while comments are closed, so there is never an unprotected form" do
        post_record
        allow(KantanPress::Config).to receive(:turnstile_secret_key).and_return(nil)

        expect { post "/hello/comments", params: valid_params }.not_to change(Comment, :count)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  # The one example that lets the real verifier run, against a stubbed
  # Cloudflare, so the field name the widget posts is covered end to end.
  it "sends the widget's token to Cloudflare" do
    open_comments
    post_record
    siteverify = stub_request(:post, "https://challenges.cloudflare.com/turnstile/v0/siteverify")
                 .with(body: { "secret" => "test-secret", "response" => "tok" })
                 .to_return(body: { success: true }.to_json)

    post "/hello/comments", params: valid_params

    expect(siteverify).to have_been_requested
    expect(Comment.count).to eq(1)
  end

  describe "through the ERB views" do
    let(:themes_root) { Pathname.new(theme_tmpdir) }

    before do
      allow(Themes::Registry).to receive_messages(builtin_root: themes_root, uploaded_root: themes_root)
      open_comments
      turnstile_says(true)
    end

    it_behaves_like "the comments section"

    it "shows the form, with Reply links" do
      comment = create(:comment, post: post_record)

      get "/hello/"

      expect(response.body).to include("post-article")
      expect(form_html).to include('action="/hello/comments"', 'data-sitekey="test-site-key"')
      reply_link = response.body[%r{<a[^>]*/hello/\?replytocom=#{comment.id}#comment-#{comment.id}[^>]*>}].to_s
      expect(reply_link).to include('rel="nofollow"')
      # The click opens the dialog, so a Turbo prefetch on hover would fetch
      # the page for nothing.
      expect(reply_link).to include('data-turbo-prefetch="false"')
    end

    it "shows the notice once, outside the dialog" do
      post "/hello/comments", params: valid_params
      follow_redirect!

      expect(response.body.scan("will appear after the author approves it").size).to eq(1)
      expect(dialog_html).not_to include("comment-notice")
    end

    it "shows the post again when the comment is refused" do
      post "/hello/comments", params: { comment: { author_name: "", content: "Keep this text" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("post-article")
      expect(form_html).to include("Keep this text")
      expect(dialog_tag).to include("data-open-on-load")
    end
  end
end
