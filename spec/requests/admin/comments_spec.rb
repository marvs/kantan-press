require "rails_helper"

RSpec.describe "Admin::Comments" do
  let(:post_record) { create(:post, title: "Index funds explained") }

  before { sign_in }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)

  describe "GET /admin/comments" do
    it "lists comments with their author and the post they are on" do
      comment(author_name: "Ana", author_email: "ana@example.com", content: "Great write-up.")

      get admin_comments_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana", "ana@example.com", "Great write-up.", "Index funds explained")
    end

    it "labels a comment with no author name as anonymous" do
      comment(author_name: "")

      get admin_comments_path

      expect(response.body).to include("Anonymous")
    end

    # All is what is not in the Trash, as in WordPress.
    it "counts all, approved, held and trashed comments" do
      create_list(:comment, 2, post: post_record, approved: true)
      comment(approved: false)
      comment(trashed_at: 1.minute.ago)

      get admin_comments_path

      expect(response.body).to include("All (3)", "Approved (2)", "Held (1)", "Trash (1)")
    end

    it "shows zero counts rather than failing when there are no comments" do
      get admin_comments_path

      expect(response.body).to include("All (0)", "Approved (0)", "Held (0)", "Trash (0)", "No comments.")
    end

    it "names the filter when it finds nothing" do
      comment(approved: true)

      get admin_comments_path(status: "held")

      expect(response.body).to include("No held comments.")
    end

    it "leaves trashed comments out of All" do
      comment(content: "Still here")
      comment(content: "In the bin", trashed_at: 1.minute.ago)

      get admin_comments_path

      expect(response.body).to include("Still here")
      expect(response.body).not_to include("In the bin")
    end

    it "shows only held comments when filtered to held" do
      comment(content: "Visible and fine", approved: true)
      comment(content: "buy pills", approved: false)
      comment(content: "binned and held", approved: false, trashed_at: 1.minute.ago)

      get admin_comments_path(status: "held")

      expect(response.body).to include("buy pills")
      expect(response.body).not_to include("Visible and fine", "binned and held")
    end

    it "shows only approved comments when filtered to approved" do
      comment(content: "Visible and fine", approved: true)
      comment(content: "buy pills", approved: false)

      get admin_comments_path(status: "approved")

      expect(response.body).to include("Visible and fine")
      expect(response.body).not_to include("buy pills")
    end

    # Comment fields are written by the public. The admin is the one page a
    # signed-in author is guaranteed to open, so it must escape them too.
    it "escapes markup the commenter wrote" do
      comment(author_name: "<img src=x onerror=alert(1)>", content: "<script>alert('xss')</script>")

      get admin_comments_path

      expect(response.body).not_to include("<script>alert('xss')</script>")
      expect(response.body).not_to include("<img src=x onerror=alert(1)>")
      expect(response.body).to include("&lt;script&gt;")
    end

    # The post page reads a comment as HTML, so an imported "[&#8230;]" shows
    # there as "[…]". The list shows the same text, and keeps markup as text.
    it "shows HTML entities as the characters they stand for" do
      comment(content: "[&#8230;] Running LLMs &hellip; &amp; more &lt;script&gt;")

      get admin_comments_path

      expect(response.body).to include("[…] Running LLMs … &amp; more &lt;script&gt;")
      expect(response.body).not_to include("&amp;#8230;")
    end

    it "shortens a comment to 140 of the characters the admin sees" do
      comment(content: "&#8230;" * 200)

      get admin_comments_path

      expect(response.body).to include("#{"…" * 137}...</td>")
    end

    it "offers Trash, not Delete, outside the Trash" do
      comment

      get admin_comments_path

      expect(response.body).to include(">Trash</button>")
      expect(response.body).not_to include(">Delete forever</button>", ">Delete</button>")
    end
  end

  describe "the Trash filter" do
    it "lists each trashed thread with its replies, and buttons only on the first comment" do
      parent = comment(author_name: "Parent", content: "Parent words")
      comment(author_name: "Child", content: "Child words", parent: parent)
      comment(content: "Kept words")
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      body = response.body
      expect(body).to include("Parent words", "Child words")
      expect(body).not_to include("Kept words")
      expect(body.index("Parent words")).to be < body.index("Child words")
      expect(body.scan(">Restore</button>").size).to eq(1)
      expect(body.scan(">Delete forever</button>").size).to eq(1)
    end

    # The arrow on a reply row is decoration. A screen reader hears the words.
    it "says in words that a row is a reply" do
      parent = comment(author_name: "Parent")
      comment(author_name: "Child", parent: parent)
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      expect(response.body).to match(%r{<tr class="is-reply">\s*<td>\s*<span class="visually-hidden">Reply: </span>Child}m)
      expect(response.body.scan("Reply: ").size).to eq(1)
    end

    it "asks before Delete forever, and counts the replies that go too" do
      parent = comment
      reply = comment(parent: parent)
      comment(parent: reply)
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      expect(response.body).to include(
        'data-turbo-confirm="Delete this comment and its 2 replies forever? You cannot undo this."'
      )
    end

    it "asks without a reply count for a comment alone" do
      Comments::Trash.call(comment)

      get admin_comments_path(status: "trash")

      expect(response.body).to include('data-turbo-confirm="Delete this comment forever? You cannot undo this."')
    end

    it "says when the Trash is empty" do
      comment

      get admin_comments_path(status: "trash")

      expect(response.body).to include("The Trash is empty.")
    end
  end

  describe "pages" do
    before { stub_const("Admin::CommentsController::PER_PAGE", 2) }

    it "splits the list, newest first, and links the pages" do
      comment(content: "Oldest words", published_at: 3.days.ago)
      comment(content: "Middle words", published_at: 2.days.ago)
      comment(content: "Newest words", published_at: 1.day.ago)

      get admin_comments_path

      expect(response.body).to include("Newest words", "Middle words", "Page 1 of 2")
      expect(response.body).not_to include("Oldest words")
      expect(response.body).to include(%(href="#{admin_comments_path(page: 2)}"))

      get admin_comments_path(page: 2)

      expect(response.body).to include("Oldest words", "Page 2 of 2")
      expect(response.body).to include(%(href="#{admin_comments_path(page: 1)}"))
    end

    it "keeps the filter in the page links" do
      3.times { comment(approved: false) }

      get admin_comments_path(status: "held")

      # The page escapes the & between the two parameters.
      expect(response.body).to include(%(href="#{ERB::Util.h(admin_comments_path(status: "held", page: 2))}"))
    end

    it "pages the Trash by thread" do
      3.times { Comments::Trash.call(comment) }

      get admin_comments_path(status: "trash")

      expect(response.body).to include("Page 1 of 2")
      expect(response.body.scan(">Restore</button>").size).to eq(2)
    end

    # Trashing the last comment on the last page comes back to a page that is gone.
    it "sends a page past the last to the last page, filter kept" do
      3.times { comment(approved: false) }

      get admin_comments_path(status: "held", page: 5)

      expect(response).to redirect_to(admin_comments_path(status: "held", page: 2))
    end

    it "sends a page past the end of a short list to page 1" do
      comment

      get admin_comments_path(status: "trash", page: 3)

      expect(response).to redirect_to(admin_comments_path(status: "trash"))
    end

    it "shows no page links when one page holds everything" do
      comment

      get admin_comments_path

      expect(response.body).not_to include("Page 1 of")
    end

    # A hand-made URL. Page 1, not a 500.
    it "reads a page that is not a number as page 1" do
      comment(content: "First page words")

      get admin_comments_path(page: "abc")
      expect(response.body).to include("First page words")

      get "#{admin_comments_path}?page[]=2"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("First page words")
    end
  end

  describe "the held badge in the admin navigation" do
    it "shows how many comments are held, on every admin page" do
      3.times { comment(approved: false) }

      get admin_posts_path

      expect(response.body).to match(%r{<span class="nav-badge" title="3 held comments">3<span class="visually-hidden"> held</span></span>})
    end

    it "is not there when nothing is held" do
      comment(approved: true)

      get admin_posts_path

      expect(response.body).not_to include("nav-badge")
    end

    it "does not count a held comment in the Trash" do
      comment(approved: false, trashed_at: 1.minute.ago)

      get admin_posts_path

      expect(response.body).not_to include("nav-badge")
    end
  end

  describe "PATCH /admin/comments/:id" do
    it "approves a held comment" do
      held = comment(approved: false)

      patch admin_comment_path(held, approved: true)

      expect(held.reload).to be_approved
      expect(response).to redirect_to(admin_comments_path)
      expect(flash[:notice]).to eq("Comment updated.")
    end

    it "holds an approved comment" do
      shown = comment(approved: true)

      patch admin_comment_path(shown, approved: false)

      expect(shown.reload).not_to be_approved
    end

    it "returns to the filtered list and page it came from" do
      held = comment(approved: false)
      held_list = admin_comments_url(status: "held", page: 2)

      patch admin_comment_path(held, approved: true), headers: { "HTTP_REFERER" => held_list }

      expect(response).to redirect_to(held_list)
    end

    it "takes the comment off the public post once held" do
      shown = comment(content: "Second thoughts", approved: true)

      patch admin_comment_path(shown, approved: false)
      get post_path(post_record.slug)

      expect(response.body).not_to include("Second thoughts")
    end
  end

  describe "PATCH /admin/comments/:id/trash" do
    it "moves a comment to the Trash and off the public post" do
      shown = comment(content: "Second thoughts")

      patch trash_admin_comment_path(shown)

      expect(shown.reload.trashed_at).to be_present
      expect(response).to redirect_to(admin_comments_path)
      expect(flash[:notice]).to eq("Comment moved to Trash.")

      get post_path(post_record.slug)
      expect(response.body).not_to include("Second thoughts")
    end

    it "takes the replies with it, and says how many" do
      parent = comment
      reply = comment(parent: parent)

      patch trash_admin_comment_path(parent)

      expect(reply.reload.trashed_at).to be_present
      expect(flash[:notice]).to eq("Comment and 1 reply moved to Trash.")
    end

    it "returns to the list and page it came from" do
      shown = comment
      list = admin_comments_url(status: "approved", page: 2)

      patch trash_admin_comment_path(shown), headers: { "HTTP_REFERER" => list }

      expect(response).to redirect_to(list)
    end

    it "says so when the comment is already in the Trash" do
      trashed = comment(trashed_at: 1.minute.ago)

      patch trash_admin_comment_path(trashed)

      expect(flash[:alert]).to eq("That comment is already in the Trash.")
    end
  end

  describe "PATCH /admin/comments/:id/restore" do
    it "puts a thread back as it was" do
      parent = comment(approved: true, content: "Back again")
      reply = comment(parent: parent, approved: false)
      Comments::Trash.call(parent)

      patch restore_admin_comment_path(parent)

      expect(parent.reload).to have_attributes(trashed_at: nil, approved: true)
      expect(reply.reload).to have_attributes(trashed_at: nil, approved: false)
      expect(flash[:notice]).to eq("Comment and 1 reply restored.")

      get post_path(post_record.slug)
      expect(response.body).to include("Back again")
    end

    it "leaves a reply that went into the Trash before its thread" do
      parent = comment
      spam = comment(parent: parent, content: "Spam reply", trashed_at: 1.day.ago)
      Comments::Trash.call(parent)

      patch restore_admin_comment_path(parent)

      expect(parent.reload.trashed_at).to be_nil
      expect(spam.reload.trashed_at).to be_present
      expect(flash[:notice]).to eq("Comment restored.")

      get admin_comments_path(status: "trash")
      expect(response.body).to include("Spam reply")
    end

    it "refuses a reply while the comment it answers is in the Trash" do
      parent = comment
      reply = comment(parent: parent)
      Comments::Trash.call(parent)

      patch restore_admin_comment_path(reply)

      expect(reply.reload.trashed_at).to be_present
      expect(flash[:alert]).to eq("Restore the comment this one replies to.")
    end

    it "says so when the comment is not in the Trash" do
      patch restore_admin_comment_path(comment)

      expect(flash[:alert]).to eq("That comment is not in the Trash.")
    end
  end

  describe "DELETE /admin/comments/:id" do
    it "deletes a trashed comment forever, replies included" do
      parent = comment
      reply = comment(parent: parent)
      Comments::Trash.call(parent)
      trash_list = admin_comments_url(status: "trash")

      expect { delete admin_comment_path(parent), headers: { "HTTP_REFERER" => trash_list } }
        .to change(Comment, :count).by(-2)

      expect(Comment.exists?(reply.id)).to be(false)
      expect(response).to redirect_to(trash_list)
      expect(flash[:notice]).to eq("Comment and 1 reply deleted forever.")
    end

    it "says so for a comment alone" do
      trashed = comment(trashed_at: 1.minute.ago)

      delete admin_comment_path(trashed)

      expect(flash[:notice]).to eq("Comment deleted forever.")
    end

    # Nothing is deleted forever in one step.
    it "refuses a comment that is not in the Trash, and deletes nothing" do
      kept = comment

      expect { delete admin_comment_path(kept) }.not_to change(Comment, :count)

      expect(flash[:alert]).to eq("Move the comment to the Trash first.")
    end
  end

  it "is not reachable signed out" do
    shown = comment
    delete session_path

    patch admin_comment_path(shown, approved: false)
    expect(response).to redirect_to(new_session_path)

    patch trash_admin_comment_path(shown)
    expect(response).to redirect_to(new_session_path)

    expect(shown.reload).to have_attributes(approved: true, trashed_at: nil)
  end
end
