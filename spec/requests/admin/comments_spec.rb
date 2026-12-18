require "rails_helper"

RSpec.describe "Admin::Comments" do
  let(:post_record) { create(:post, title: "Index funds explained") }

  before { sign_in }

  describe "GET /admin/comments" do
    it "lists comments with their author and the post they are on" do
      create(:comment, post: post_record, author_name: "Ana", author_email: "ana@example.com",
                       content: "Great write-up.")

      get admin_comments_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ana", "ana@example.com", "Great write-up.", "Index funds explained")
    end

    it "labels a comment with no author name as anonymous" do
      create(:comment, post: post_record, author_name: "")

      get admin_comments_path

      expect(response.body).to include("Anonymous")
    end

    it "counts all, approved and held comments" do
      create_list(:comment, 2, post: post_record, approved: true)
      create(:comment, post: post_record, approved: false)

      get admin_comments_path

      expect(response.body).to include("All (3)", "Approved (2)", "Held (1)")
    end

    it "shows zero counts rather than failing when there are no comments" do
      get admin_comments_path

      expect(response.body).to include("All (0)", "Approved (0)", "Held (0)", "No comments.")
    end

    it "shows only held comments when filtered to held" do
      create(:comment, post: post_record, content: "Visible and fine", approved: true)
      create(:comment, post: post_record, content: "buy pills", approved: false)

      get admin_comments_path(approved: "false")

      expect(response.body).to include("buy pills")
      expect(response.body).not_to include("Visible and fine")
    end

    it "shows only approved comments when filtered to approved" do
      create(:comment, post: post_record, content: "Visible and fine", approved: true)
      create(:comment, post: post_record, content: "buy pills", approved: false)

      get admin_comments_path(approved: "true")

      expect(response.body).to include("Visible and fine")
      expect(response.body).not_to include("buy pills")
    end

    # Comment fields are written by the public. The admin is the one page a
    # signed-in author is guaranteed to open, so it must escape them too.
    it "escapes markup the commenter wrote" do
      create(:comment, post: post_record, author_name: "<img src=x onerror=alert(1)>",
                       content: "<script>alert('xss')</script>")

      get admin_comments_path

      expect(response.body).not_to include("<script>alert('xss')</script>")
      expect(response.body).not_to include("<img src=x onerror=alert(1)>")
      expect(response.body).to include("&lt;script&gt;")
    end
  end

  describe "PATCH /admin/comments/:id" do
    it "approves a held comment" do
      comment = create(:comment, post: post_record, approved: false)

      patch admin_comment_path(comment, approved: true)

      expect(comment.reload).to be_approved
      expect(response).to redirect_to(admin_comments_path)
      expect(flash[:notice]).to eq("Comment updated.")
    end

    it "holds an approved comment" do
      comment = create(:comment, post: post_record, approved: true)

      patch admin_comment_path(comment, approved: false)

      expect(comment.reload).not_to be_approved
    end

    it "returns to the filtered list it came from" do
      comment = create(:comment, post: post_record, approved: false)
      held_list = admin_comments_url(approved: false)

      patch admin_comment_path(comment, approved: true), headers: { "HTTP_REFERER" => held_list }

      expect(response).to redirect_to(held_list)
    end

    it "takes the comment off the public post once held" do
      comment = create(:comment, post: post_record, content: "Second thoughts", approved: true)

      patch admin_comment_path(comment, approved: false)
      get post_path(post_record.slug)

      expect(response.body).not_to include("Second thoughts")
    end
  end

  describe "DELETE /admin/comments/:id" do
    it "deletes the comment" do
      comment = create(:comment, post: post_record)

      expect { delete admin_comment_path(comment) }.to change(Comment, :count).by(-1)

      expect(response).to redirect_to(admin_comments_path)
      expect(flash[:notice]).to eq("Comment deleted.")
    end

    # Imported threads have replies pointing at their parent with a foreign
    # key, so deleting a parent must take its replies with it rather than fail.
    it "deletes a comment that has replies, replies included" do
      parent = create(:comment, post: post_record)
      reply = create(:comment, post: post_record, parent: parent)

      delete admin_comment_path(parent)

      expect(Comment.exists?(parent.id)).to be(false)
      expect(Comment.exists?(reply.id)).to be(false)
    end
  end

  it "is not reachable signed out" do
    comment = create(:comment, post: post_record)
    delete session_path

    patch admin_comment_path(comment, approved: false)

    expect(response).to redirect_to(new_session_path)
    expect(comment.reload).to be_approved
  end
end
