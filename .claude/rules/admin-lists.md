---
paths:
  - "app/controllers/admin/**/*.rb"
  - "app/views/admin/**/*.erb"
  - "app/views/layouts/admin.html.erb"
  - "app/helpers/admin_helper.rb"
  - "app/assets/stylesheets/**/*.css"
---

# Admin list pages

The Comments page is the worked example: `Admin::CommentsController` and its view.
`.kantan-dev/docs/20261221_post_comments.md` explains it.

- **Page with the repo's own `offset` and `limit`, not a gem.** Read the page with
  `[params[:page].to_s.to_i, 1].max`. The `to_s` makes a hand-made `page[]=2` read as
  page 1 instead of raising. Order by the date and then `id`, or a row can show on two
  pages or on none.
- **Redirect a page past the end to the last page.** An action that removes the last row
  of the last page returns there through `redirect_back`.
- **A filter is one parameter, read with `presence_in(ALLOWED)`.** Any other value gives
  the unfiltered list. Build each page link with the route helper and the filter in it.
- **Every row action returns with `redirect_back`** and a `fallback_location`, so the
  admin stays on the same filter and page.
- **Removing a row takes two steps.** First a Trash, which Restore undoes, so it asks no
  question. Then Delete forever, from the Trash only: it asks first, its question counts
  everything that goes with the row, and its action refuses a row that is not in the
  Trash.
- **A question, its button and its notice use one verb:** "Delete forever", "Delete this
  comment forever?", "Comment deleted forever."
- **Show text that a reader or an import wrote as the public page reads it.** Decode its
  entities, keep its tags as text so the admin sees a spammer's markup, and shorten it
  with `String#truncate`. The view escapes it once. `AdminHelper#comment_preview`.
- **The admin bar wraps below 720px; it never scrolls.** After adding a link to it, check
  that every link is on screen at 320px.
- **A count in the admin bar comes from a helper that returns nil at zero.** Put the words
  a screen reader needs in a `.visually-hidden` span, after a space, so the link name
  does not run together. `AdminHelper#held_comments_badge`.
- **CSS `content` that only decorates gets empty alt text, on a second line:**
  `content: "\21B3"; content: "\21B3" / "";`. A browser that cannot read the second
  line keeps the first. If the decoration carries meaning, say it in a
  `.visually-hidden` span as well. The reply rows on the Trash filter.
