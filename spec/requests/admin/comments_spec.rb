require "rails_helper"

RSpec.describe "Admin::Comments" do
  let(:post_record) { create(:post, title: "Index funds explained") }

  before { sign_in }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)
  def page = Nokogiri::HTML5(response.body)
  def rows = page.css("main article")
  def buttons(row) = row.css("button").map(&:text)

  describe "the tabs" do
    # All is what is not in the Trash, as in WordPress.
    before do
      create_list(:comment, 2, post: post_record, approved: true)
      comment(approved: false)
      comment(approved: true, trashed_at: 1.minute.ago)
      comment(approved: false, trashed_at: 1.minute.ago)
    end

    it "count every comment, whichever tab is open" do
      [ admin_comments_path, admin_comments_path(status: "trash") ].each do |path|
        get path

        expect(page.css(".tabs a").map(&:text)).to eq([ "Held 1", "Approved 2", "All 3", "Trash 2" ]), path
      end
    end

    # The comments that wait for the admin come first.
    it "open on the held comments" do
      { admin_comments_path => "Held 1", admin_comments_path(status: "held") => "Held 1",
        admin_comments_path(status: "bogus") => "Held 1", admin_comments_path(status: "approved") => "Approved 2",
        admin_comments_path(status: "all") => "All 3", admin_comments_path(status: "trash") => "Trash 2" }.each do |path, tab|
        get path

        expect(page.css(".tabs [aria-current]").map(&:text)).to eq([ tab ]), path
      end
    end

    it "show the comments they name" do
      { nil => [ false ], "approved" => [ true, true ], "all" => [ true, true, false ] }.each do |status, approved|
        get admin_comments_path(status: status)

        expect(rows.size).to eq(approved.size), status.inspect
        expect(rows.count { |row| buttons(row).first == "Hold" }).to eq(approved.count(true)), status.inspect
      end
    end
  end

  describe "a comment" do
    it "shows who wrote it, when, what, and on which post" do
      comment(author_name: "Ana Cruz", author_email: "ana@example.com", content: "Great write-up.",
              approved: false, published_at: 2.hours.ago)

      get admin_comments_path

      expect(rows.sole.text.squish).to include("Ana Cruz", "ana@example.com", "About 2 hours ago", "Great write-up.")
      expect(rows.sole.at_css("a").text).to eq("Index funds explained")
      expect(rows.sole.at_css("a")["href"]).to eq(edit_admin_post_path(post_record))
    end

    # The form asks for a name only, so most comments have no email.
    it "leaves no empty line where there is no email" do
      comment(author_email: "", approved: false)

      get admin_comments_path

      expect(rows.sole.css(".comment__email")).to be_empty
    end

    it "says Anonymous where there is no name" do
      comment(author_name: "", approved: false)

      get admin_comments_path

      expect(rows.sole.at_css(".comment__name").text).to eq("Anonymous")
      expect(rows.sole.at_css(".avatar").text).to eq("A")
    end

    # Every row has the same buttons, so each row says whose comment it is.
    it "has its author's name as the name of its row, and skips the initials" do
      comment(author_name: "Ana Cruz", approved: false)

      get admin_comments_path

      expect(page.at_css("##{rows.sole["aria-labelledby"]}").text).to eq("Ana Cruz")
      expect(rows.sole.at_css(".avatar").text).to eq("AC")
      expect(rows.sole.at_css(".avatar")["aria-hidden"]).to eq("true")
    end

    it "shows the whole of it, with its line breaks" do
      text = "First line\nSecond line\n\n#{"word " * 300}the end."
      comment(content: text, approved: false)

      get admin_comments_path

      expect(rows.sole.at_css(".comment__text").text).to eq(text)
    end

    it "makes one empty line of a run of them" do
      comment(content: "\n\nBuy\n\n\n \n\n\npills\n\n\n", approved: false)

      get admin_comments_path

      expect(rows.sole.at_css(".comment__text").text).to eq("Buy\n\npills")
    end

    # Comment fields are written by the public. The admin is the one page a
    # signed-in author is guaranteed to open, so it must escape them too.
    it "escapes markup the commenter wrote" do
      comment(author_name: "<img src=x onerror=alert(1)>", author_email: "<b>me</b>",
              content: "<script>alert('xss')</script>", approved: false)

      get admin_comments_path

      expect(rows.sole.css("img, script, b")).to be_empty
      expect(rows.sole.at_css(".comment__name").text).to eq("<img src=x onerror=alert(1)>")
      expect(rows.sole.at_css(".comment__email").text).to eq("<b>me</b>")
      expect(rows.sole.at_css(".comment__text").text).to eq("<script>alert('xss')</script>")
    end

    # The post page reads a comment as HTML, so an imported "[&#8230;]" shows
    # there as "[…]". The list shows the same text, and keeps markup as text.
    it "shows HTML entities as the characters they stand for" do
      comment(author_name: "Tom &amp; Ana", content: "[&#8230;] LLMs &hellip; &amp; more &lt;script&gt; <a>", approved: false)

      get admin_comments_path

      expect(rows.sole.at_css(".comment__name").text).to eq("Tom & Ana")
      expect(rows.sole.at_css(".comment__text").text).to eq("[…] LLMs … & more <script> <a>")
    end

    it "offers Approve or Hold, and Trash but not Delete" do
      comment(approved: false)
      comment(approved: true)

      get admin_comments_path(status: "all")

      expect(rows.map { |row| buttons(row) }).to contain_exactly([ "Approve", "Trash" ], [ "Hold", "Trash" ])
    end

    # The tabs Held and Approved say it themselves.
    it "says if it is approved or held where both are in one list" do
      comment(approved: false)
      comment(approved: true)

      get admin_comments_path(status: "all")
      expect(rows.map { |row| row.at_css(".status").text }).to contain_exactly("Held", "Approved")

      get admin_comments_path
      expect(page.css(".status")).to be_empty
    end
  end

  describe "a tab with nothing in it" do
    it "says so" do
      { nil => "Nothing is waiting. New comments appear here first.", "approved" => "No comments.",
        "all" => "No comments.", "trash" => "The Trash is empty." }.each do |status, text|
        get admin_comments_path(status: status)

        expect(page.at_css(".empty").text.squish).to eq(text), status.inspect
      end
    end

    it "does not promise that new comments wait when they do not" do
      SiteSetting.set("publish_new_comments", "1")

      get admin_comments_path

      expect(page.at_css(".empty").text.squish).to eq("Nothing is waiting. New comments are published at once.")
    end
  end

  describe "the Trash" do
    it "keeps a thread together, with buttons only on its first comment" do
      parent = comment(author_name: "Parent", content: "Parent words")
      comment(author_name: "Child", content: "Child words", parent: parent)
      comment(content: "Kept words")
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      expect(rows.map { |row| row.at_css(".comment__text").text }).to eq([ "Parent words", "Child words" ])
      expect(rows.map { |row| buttons(row) }).to eq([ [ "Restore", "Delete forever" ], [] ])
    end

    # The indent of a reply is for the eye. A screen reader hears the word.
    it "says in words that a comment is a reply" do
      parent = comment(author_name: "Parent")
      comment(author_name: "Child", parent: parent)
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      expect(rows.map { |row| row.at_css(".comment__name").text.squish }).to eq([ "Parent", "Reply: Child" ])
      expect(rows.map { |row| row["class"].split.include?("is-reply") }).to eq([ false, true ])
    end

    # What it was is what Restore makes it again.
    it "says when a comment went into the Trash and what it was before" do
      comment(approved: true, trashed_at: 3.days.ago)
      comment(approved: false, trashed_at: 2.hours.ago)

      get admin_comments_path(status: "trash")

      expect(rows.map { |row| row.text.squish }).to match([
        a_string_including("Trashed about 2 hours ago, was held"), a_string_including("Trashed 3 days ago, was approved")
      ])
    end

    it "asks before Delete forever, and counts the replies that go too" do
      parent = comment
      reply = comment(parent: parent)
      comment(parent: reply)
      Comments::Trash.call(parent)

      get admin_comments_path(status: "trash")

      expect(page.at_css("[data-turbo-confirm]")["data-turbo-confirm"])
        .to eq("Delete this comment and its 2 replies forever? You cannot undo this.")
    end

    it "asks without a reply count for a comment alone" do
      Comments::Trash.call(comment)

      get admin_comments_path(status: "trash")

      expect(page.at_css("[data-turbo-confirm]")["data-turbo-confirm"])
        .to eq("Delete this comment forever? You cannot undo this.")
    end
  end

  describe "pages" do
    before { stub_const("Admin::CommentsController::PER_PAGE", 2) }

    def texts = rows.map { |row| row.at_css(".comment__text").text }
    def page_links = page.css(".pager a").map { |link| link["href"] }

    it "splits the list, newest first, and links the pages" do
      comment(content: "Oldest words", published_at: 3.days.ago)
      comment(content: "Middle words", published_at: 2.days.ago)
      comment(content: "Newest words", published_at: 1.day.ago)

      get admin_comments_path(status: "approved")

      expect(texts).to eq([ "Newest words", "Middle words" ])
      expect(page.at_css(".pager").text).to include("Page 1 of 2")
      expect(page_links).to eq([ admin_comments_path(status: "approved", page: 2) ])

      get admin_comments_path(status: "approved", page: 2)

      expect(texts).to eq([ "Oldest words" ])
      expect(page.at_css(".pager").text).to include("Page 2 of 2")
      expect(page_links).to eq([ admin_comments_path(status: "approved") ])
    end

    it "keeps the address of the first tab short" do
      3.times { comment(approved: false) }

      get admin_comments_path(status: "held")

      expect(page_links).to eq([ admin_comments_path(page: 2) ])
    end

    it "pages the Trash by thread" do
      3.times { Comments::Trash.call(comment) }

      get admin_comments_path(status: "trash")

      expect(page.at_css(".pager").text).to include("Page 1 of 2")
      expect(rows.size).to eq(2)
    end

    # Trashing the last comment on the last page comes back to a page that is gone.
    it "sends a page past the last to the last page, tab kept" do
      3.times { comment(approved: true) }

      get admin_comments_path(status: "approved", page: 5)

      expect(response).to redirect_to(admin_comments_path(status: "approved", page: 2))
    end

    it "sends a page past the end of a short list to page 1" do
      get admin_comments_path(status: "trash", page: 3)

      expect(response).to redirect_to(admin_comments_path(status: "trash"))
    end

    it "shows no page links when one page holds everything" do
      comment(approved: false)

      get admin_comments_path

      expect(page.css(".pager")).to be_empty
    end

    # A hand-made URL. Page 1, not a 500.
    it "reads a page that is not a number as page 1" do
      comment(content: "First page words", approved: false)

      [ "?page=abc", "?page[]=2", "?status[]=trash" ].each do |query|
        get "#{admin_comments_path}#{query}"

        expect(texts).to eq([ "First page words" ]), query
      end
    end
  end

  describe "the held badge in the admin navigation" do
    it "shows how many comments are held, on every admin page" do
      3.times { comment(approved: false) }

      get admin_posts_path

      # Read as "Comments 3 held". The space keeps the words apart.
      link = Nokogiri::HTML5(response.body).at_css(%(.rail a[href="#{admin_comments_path}"]))
      expect(link.text.squish).to eq("Comments 3 held")
      expect(link.at_css(".rail__badge")["title"]).to eq("3 held comments")
    end

    it "is not there when nothing is held" do
      comment(approved: true)

      get admin_posts_path

      expect(response.body).not_to include("rail__badge")
    end

    it "does not count a held comment in the Trash" do
      comment(approved: false, trashed_at: 1.minute.ago)

      get admin_posts_path

      expect(response.body).not_to include("rail__badge")
    end
  end

  describe "PATCH /admin/comments/:id" do
    it "approves a held comment" do
      held = comment(approved: false)

      patch admin_comment_path(held, approved: true)

      expect(held.reload).to be_approved
      expect(response).to redirect_to(admin_comments_path)
      expect(flash[:notice]).to eq("Comment approved.")
    end

    it "holds an approved comment" do
      shown = comment(approved: true)

      patch admin_comment_path(shown, approved: false)

      expect(shown.reload).not_to be_approved
      expect(flash[:notice]).to eq("Comment held.")
    end

    # From a page that was open before the comment went into the Trash. It would
    # say "Comment approved." of a comment that nobody can see.
    it "leaves a comment in the Trash alone, and says what to do" do
      trashed = comment(approved: false, trashed_at: 1.minute.ago)

      patch admin_comment_path(trashed, approved: true)

      expect(trashed.reload).not_to be_approved
      expect(flash[:alert]).to eq("That comment is in the Trash. Restore it first.")
    end

    it "returns to the filtered list and page it came from" do
      held = comment(approved: false)
      list = admin_comments_url(status: "all", page: 2)

      patch admin_comment_path(held, approved: true), headers: { "HTTP_REFERER" => list }

      expect(response).to redirect_to(list)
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
