---
paths:
  - "themes/**/*.liquid"
  - "themes/**/*.css"
  - "themes/**/*.js"
  - "themes/**/theme.json"
  - "app/services/themes/**/*.rb"
  - "app/controllers/admin/theme_previews_controller.rb"
  - "app/javascript/theme_preview.js"
  - "spec/requests/independent_theme_spec.rb"
---

# The Independent theme

`CLAUDE.md` ("Themes") has the rules for every theme. These add to it for
`themes/independent/`. `.kantan-dev/docs/20261227_independent_redesign.md` explains the
design. `public-scripts.md` says how to check a script in Chrome.

- **Leave the font family and size of the content alone** (`.entry-content`, `.excerpt`,
  `.comment__body`). The owner asked for that. Compare the computed styles of real posts
  before and after a change to `theme.css`.
- **Take colours from the tokens at the top of `theme.css`.** They are mixed from the
  accent, so one setting recolours the site. Text sits on, or has, `--band` and `--link`
  only: their lightness has a cap, so a pale accent stays readable. The accent itself only
  decorates. Check the contrast with a white and a yellow accent.
- **Give a token a plain hex value first, and make `@supports` ask about the exact syntax
  of the next value.** The browser does not check a custom property when it reads it. A
  value it cannot compute removes the colour and does not fall back to the plain one.
- **When a script fills a part of the page, the template decides if the part is there, and
  the stylesheet keeps its place.** The text then does not move when the script runs. Give
  the place back under `@media (scripting: none)`. The "Sections" list: `post.liquid`
  and `listSections` in `theme.js`.
- **Never `assign` or `capture` a piece of `post.body_html`.** Liquid counts its bytes
  against `assign_score_limit`, and a long post raises. Assign a number instead:
  `{% assign n = post.body_html | split: "<h2" | size %}`.
- **A change to a list row goes into `index.liquid`, `archive.liquid` and
  `search.liquid`.** There is no `{% render %}`, so each one has a copy. `post.liquid` has a
  copy of the picture box.
- **A picture that links where the title beside it links gets `aria-hidden="true"
  tabindex="-1"`,** so a keyboard and a screen reader meet one link per post. A post with
  no cover shows its date in that box.
- **Lay a list row out with `@container`, not `@media`.** Its panel is narrower beside the
  topics on a wide screen than alone on a tablet.
- **A script moves the page on load only for a reader who arrives.** On a reload or a
  return, the browser goes back to the reader's own place, and a scroll from a script takes
  them away from it. Ask for the type `navigate`: the end of `listSections` in `theme.js`.
- **A spec that a title is absent looks inside `<main>`.** The footer links every page, and
  the header most of them. "keeps pages out of the post list" in `public_site_spec.rb`.
- **No script runs in the theme preview, for any theme.** The admin can look at an uploaded
  theme before they decide to trust it, and its script would have the admin's session. Never
  add `allow-scripts` to the policy or to the frame.
  `Admin::ThemePreviewsController::POLICY`.
- **The preview shows a value only if Save would take it.** The value goes into the theme's
  CSS as it is. `Theme#settings_with`.
- **A colour setting names its swatches in `options`, and a setting that shows on one page
  names that page in `"preview"`.** `Themes::Setting` checks both. `docs/THEMES.md`.
- **Change the type of `.entry-content` in `theme.css` and in `admin.css` together.** The
  editor shows the text as a reader sees it.
