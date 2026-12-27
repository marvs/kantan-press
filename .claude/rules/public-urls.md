---
paths:
  - "config/routes.rb"
  - "app/controllers/**/*.rb"
  - "app/views/**/*.erb"
  - "app/services/themes/**/*.rb"
  - "app/services/wordpress/**/*.rb"
  - "themes/**/*.liquid"
  - "spec/requests/**/*.rb"
---

# Public URLs

Every public page answers at one path, and that path ends with a slash, as
WordPress wrote it: `/slug/`, `/category/ai/`, `/2016/01/`. The other form is a
301. `.kantan-dev/docs/20261218_seo_canonical_urls.md` explains why.

- **The `defaults trailing_slash: true` block in `config/routes.rb` decides the
  URL form.** A new public page route goes inside it. The default reaches every
  named helper, so build links only with route helpers, the drops' `url`, or the
  Liquid filters. A hand-built `"/#{slug}"` costs every visit a redirect.
- **A public `show` action calls `redirect_to_canonical_path` after its record
  lookup,** with the record's route helper path, then `return if performed?`.
  Calling it before the lookup adds a hop in front of every 404 and every
  imported `Redirect`. Build the target from the record, never from the request:
  a path that starts with `//` becomes an off-site redirect.
  `CategoriesController#show` is the shortest example.
- **A public list of posts goes through `PostListing#list_posts`.** Give it the scope, and
  a block that builds a page's path from its number. It reads `?page=`, shows the last page
  for a number past the end, and sets `@posts`, `@total_count` and `@pagination`. Page one
  has no `?page=1`: `page_param` is nil there, and the route helper leaves it out. Put
  `page_param` in the canonical URL too, so each page names itself.
  `CategoriesController#show`.
- **`request.path` never ends with a slash.** The router normalizes `PATH_INFO`
  before dispatch. Use `request.original_fullpath` to see what the client sent.
- **A stored link or redirect target to a post comes from `post_path`,** not
  from string interpolation. `Wordpress::Importer#record_permalink_redirect` is
  the example.
- **Request specs request the canonical path:** `get "/hello/"`. The slash-less
  form is a 301, so a spec that requests it tests the redirect, not the page.
