---
paths:
  - "app/views/**/*.erb"
  - "app/helpers/**/*.rb"
  - "app/services/themes/**/*.rb"
  - "themes/**/*.liquid"
---

# URLs from someone else

- **A URL that came from an import, an upload or a reader goes into an `href`
  only through `KantanPress::SafeUrl.call(url)`.** It returns the URL for `http`
  and `https`, and nil for anything else. HTML escaping does not stop a
  `javascript:` or `data:` href: the browser runs it on a click. A drop still runs
  the result through `h`, and `link_to` escapes it. `CommentDrop#author_url`, the
  author link in `posts/show.html.erb`, and `AdminHelper#theme_author` (from an uploaded
  `theme.json`) are the examples. Where nobody needs to click, print the URL as text: the
  source of a file in `admin/media_items/show.html.erb`.
- **Give the drop and the ERB view the same check.** The ERB views show when a
  theme fails, so a check that lives only in a drop leaves them open. Cover both
  with a shared request example that runs under the theme and under the ERB views,
  as `spec/requests/comments_spec.rb` does.
