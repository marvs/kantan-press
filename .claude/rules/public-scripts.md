---
paths:
  - "app/views/**/*.erb"
  - "app/assets/stylesheets/**/*.css"
  - "themes/**/*.liquid"
  - "themes/**/*.css"
---

# Scripts on the public site

The public site has no JavaScript build step. A script that a theme must not be
able to leave out goes inline in the partial the app renders. The comment dialog
in `comments/_form.html.erb` is the worked example, and
`.kantan-dev/docs/20261221_comment_dialog.md` explains it.

- **An inline script runs again on each Turbo visit to an ERB view.** Set up each
  new element once, and mark it with a JavaScript property
  (`respond.kantanReady = true`), not a `data-` attribute. Turbo caches a copy of
  the page's HTML for the Back button: the copy keeps attributes but loses
  listeners, so an attribute guard leaves the restored page dead. Add a
  document-wide listener once per window (`window.kantanCommentClicks`), and look
  up the current element inside it.
- **Remove a "do this on load" attribute once the script has acted on it**
  (`data-open-on-load`), or Turbo's cached copy acts on it again.
- **A control that needs JavaScript renders with `hidden`, and the script removes
  it.** Put a `<noscript>` note beside it that says why. Any `display` rule beats
  the browser's own `[hidden]` rule, so each stylesheet that styles the control
  restates `.the-control[hidden] { display: none; }`. The ERB stylesheet's global
  `button` rule already sets `display`.
- **A link that a script handles on click gets `data-turbo-prefetch="false"` in
  the ERB views.** Turbo 8 fetches a link's page on hover, and the click no
  longer uses it. The Reply link in `posts/show.html.erb`.
- **A rule in `application.css` must out-specify the plain control rules at its end**
  (`button`, `input[type=submit]`, `input[type=text]`, `textarea`), which the sign-in page
  uses too. Prefix it with the section's class (`.comments .comment-form__submit`). The
  admin's rules are in `admin.css`, which no public page loads.
- **The suite has no system specs, so no spec runs a script.** Request specs
  cover the markup. Check the behaviour in headless Chrome, against a copy of the
  development database and with the Turnstile test keys. To see the ERB views,
  start the app with `Themes::Registry.builtin_root` and `uploaded_root` pointed
  at an empty directory.
- **A script that opens every page signs in once, shares the cookie, and compares the
  address of each page with the one it asked for.** The app refuses more than ten sign-ins
  in three minutes, and the sign-in form then passes for a page without a problem.
