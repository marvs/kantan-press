---
paths:
  - "app/controllers/**/*.rb"
  - "app/views/**/*.erb"
  - "app/models/**/*.rb"
  - "app/services/**/*.rb"
  - "themes/**/*.liquid"
  - "spec/requests/**/*.rb"
---

# Forms on the public site

The comment form is the worked example. `.kantan-dev/docs/20261221_post_comments.md`
and `.kantan-dev/docs/20261221_comment_dialog.md` explain it. For the script that
opens it, see `public-scripts.md`.

- **The app renders a public form, and the theme only prints it.** Render the ERB
  partial with `render_to_string` and hand the result to the theme through a
  `*_html` drop field. The CSRF token, the field names and any widget are then
  right under every theme, an imported one too. `PostRendering#comment_form_html`.
- **The partial prints its own messages, from a flash key of its own.** No public
  page prints `:notice` or `:alert`. A message under one of them never shows, or
  shows later, on a page of the admin. `flash[:comment_notice]` in
  `comments/_form.html.erb`.
- **A refused submit renders the page again with status 422 and what the reader
  typed.** Share the page's render between its own action and the form's action
  through a concern. Name the ERB fallback as a path (`"posts/show"`), because
  `:show` resolves against the calling controller. `PostRendering#render_post`.
- **Rules for what the public sends go in a validation context** (`on: :reader`,
  saved with `context: :reader`). Imported rows that break them still save.
  `Comment`.
- **Turn `\r\n` into `\n` before a server-side length cap on a textarea.** The
  browser's `maxlength` counts a line break as one character, then sends two.
  `Comments::Create#text`.
- **Render a third-party widget explicitly** (`?render=explicit&onload=…`, then
  render each empty box). Turbo runs body scripts again on each visit to an ERB
  view, but a widget's automatic render scans the page only on the script's
  first load. The Turnstile script in `comments/_form.html.erb`.
- **Render a widget inside a `<dialog>` when the dialog first opens,** and again
  from the widget's `onload` callback if the script arrives later. A box in a
  closed dialog has no size. `renderTurnstile` in `comments/_form.html.erb`.
- **To place a form fragment inside a theme's own layout, give its wrapper
  `display: contents` in the bundled stylesheets.** Its children then join the
  theme's flex row, as the comment button joins the count in the comments header.
  An element with `display: contents` has no box, so never send a redirect or a
  link to its id: aim at a child, such as `#comment-notice`. Say where to print
  the field in `docs/THEMES.md`.
- **A page with a form sets the session cookie on every view,** because the CSRF
  token lives in the session. Never cache such a page at the edge, or readers
  share one token and their submits fail.
- **The test environment turns off forgery protection.** A spec about the CSRF
  token or the session cookie sets `ActionController::Base.allow_forgery_protection
  = true` in an `around` block, or it proves nothing. When the spec signs in first,
  set it in a `before` and set it back in an `after`: an `around` starts before
  `sign_in`, whose request has no token. `spec/requests/admin/post_previews_spec.rb`.
