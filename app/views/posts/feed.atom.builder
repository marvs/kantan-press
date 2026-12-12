atom_feed do |feed|
  feed.title("Kantan Press")
  feed.updated(@posts.first&.published_at)

  @posts.each do |post|
    feed.entry(post, url: post_url(post.slug), published: post.published_at) do |entry|
      entry.title(post.title)
      entry.content(post.content.to_s, type: "html")
      # The byline, not the email: the feed is public and the email is the
      # author's sign-in name.
      entry.author { |author| author.name(post.author&.byline.presence || "Kantan Press") }
    end
  end
end
