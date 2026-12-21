module AdminHelper
  def admin_nav_class(section)
    controller_name == section ? "active" : nil
  end

  # Puts the already-selected terms at the top of a checkbox list. Without this
  # a selection can sit below the scroll fold, so a post looks uncategorised
  # when it isn't.
  def selected_first(collection, selected_ids)
    collection.to_a.partition { |record| selected_ids.include?(record.id) }.flatten
  end

  # The number of held comments, on the Comments link of every admin page, so
  # a new comment that waits for approval is seen at once. A held comment in
  # the Trash does not count. The leading space keeps "Comments 3 held" apart
  # for a screen reader.
  def held_comments_badge
    held = Comment.held.count
    return if held.zero?

    safe_join([ " ", tag.span(class: "nav-badge", title: pluralize(held, "held comment")) do
      safe_join([ held, tag.span(" held", class: "visually-hidden") ])
    end ])
  end

  # Delete forever takes the replies too, so the question counts them.
  def delete_forever_confirm(replies)
    what = replies.zero? ? "this comment" : "this comment and its #{pluralize(replies, "reply")}"
    "Delete #{what} forever? You cannot undo this."
  end

  # A comment in an admin list, as the post page reads it: the post page treats
  # a comment as HTML, so an imported "[&#8230;]" shows there as "[…]". Tags
  # stay as text, so the admin still sees markup a reader typed, such as a
  # spammer's link.
  #
  # Plain text, shortened with String#truncate: the view escapes it once.
  def comment_preview(content) = KantanPress::DecodeEntities.call(content).squish.truncate(140)

  def status_pill(status)
    tag.span(status.to_s.humanize, class: "pill pill-#{status}")
  end

  def import_summary(import)
    return "—" if import.stats.blank?

    import.stats.sort.filter_map do |kind, tallies|
      created = tallies["created"].to_i
      "#{created} #{kind}" if created.positive?
    end.join(", ").presence || "nothing new"
  end
end
