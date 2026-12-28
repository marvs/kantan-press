---
paths:
  - "app/controllers/admin/**/*.rb"
  - "app/controllers/concerns/admin/**/*.rb"
  - "app/views/admin/**/*.erb"
  - "app/views/layouts/admin.html.erb"
  - "app/helpers/admin_helper.rb"
  - "app/assets/stylesheets/**/*.css"
---

# Admin list pages

The Posts page is the worked example: `Admin::PostsController`, `admin/posts/index.html.erb`
and `_row.html.erb`. `.kantan-dev/docs/20261227_independent_redesign.md` ("Follow-up 2")
explains it. Comments and Media work the same way.

- **Page with `Admin::Paging`, not a gem.** `rows_of_page(scope, PER_PAGE)` gives the rows,
  `list_path(page)` builds an address with the filter in it, and `admin/shared/_pager`
  prints the links. Order the scope by the date and then `id`, or a row can show on two
  pages or on none.
- **End `index` with `redirect_past_the_end`.** An action that removes the last row of the
  last page returns there through `redirect_back`.
- **A filter is one parameter, read with `presence_in(ALLOWED)`.** Any other value gives the
  first tab. Read it with `page_params` or `.to_s`: a hand-made `status[]=x` is not a String.
- **Every row action returns with `redirect_back`** and a `fallback_location`, so the admin
  stays on the same tab and page. The exception is an action that can come from the page of
  the row it removes: send `page_params` along and redirect to the list. "Delete post".
- **The list keeps its place after an action, and the notice stays in view:**
  `turbo_refreshes_with scroll: :preserve` in the view, `position: sticky` on `.flash`.
- **Removing a comment takes two steps.** First a Trash, which Restore undoes, so it asks no
  question. Then Delete forever, from the Trash only, and its action refuses a row that is
  not in the Trash. What has no Trash, such as a post, asks before the one step.
- **The question before a delete counts everything that goes with the row.**
  `AdminHelper#delete_post_confirm`, `#delete_forever_confirm`.
- **A question, its button and its notice use one verb,** and it names what happens to this
  row. "Delete forever", "Delete this comment forever?", "Comment deleted forever." A draft
  with a later date has "Schedule", not "Publish".
- **Say how long ago something was with `AdminHelper#friendly_time`.** It counts back from now.
  A count of dates is wrong just after midnight: a text of five minutes ago is then from
  "yesterday".
- **A number for each row comes from one grouped query in the controller**
  (`@comment_counts`), never from the row. Count the queries of the list with few rows and
  with more: "does not ask the database again for each row" in `post_list_spec.rb`.
- **A row shows one action, and a menu with the others.** The menu is the browser's own
  `popover`: no script, and no panel cuts it off. `admin/posts/_row.html.erb`.
- **A row turns into a block when its panel is narrow.** Give the table `.list-table`, and
  the cells `cell-main`, `cell-more`, `cell-status`, `cell-date` and `cell-actions`. Put
  "Not yet" or "None" in `.table__blank`, which hides where the column has no heading.
  Nothing scrolls sideways at 320px.
- **Show text that a reader or an import wrote as the public page reads it.** Decode its
  entities, and keep its tags as text so the admin sees a spammer's markup. The view escapes
  it once. A long text scrolls in its own row. `AdminHelper#comment_text`.
- **Below 800px the rail lies at the top of the page, with every link on the screen.** After
  you add a link, check that at 320px.
- **A count in the rail comes from a helper that returns nil at zero.** Put the words
  a screen reader needs in a `.visually-hidden` span, after a space, so the link name
  does not run together. `AdminHelper#held_comments_badge`.
- **What only an indent, a dot or a picture shows, say in a word too.** "Reply: " in a
  `.visually-hidden` span in `comments/_comment.html.erb`, and the state beside its dot in
  `AdminHelper#status_dot`. CSS `content` that only decorates gets empty alt text, on a
  second line: `content: "\00b7"; content: "\00b7" / "";`. The dots in the theme's
  `theme.css`.
