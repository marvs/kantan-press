---
paths:
  - "app/**/*.rb"
  - "app/views/**/*.erb"
---

# JSON inside a `<script>` element

- **Escape JSON for the element with `ERB::Util.json_escape(data.to_json)`**
  before you put it in a `<script>` (JSON-LD, inline config). It turns `<`, `>`
  and `&` into `\u003c` and its siblings, so a value that contains `</script>`
  cannot end the element early. A JSON parser reads the escapes back as the
  original characters. Do not rely on Rails' `to_json` escaping alone: it is a
  global setting that one initializer can turn off.
- **A script reads it with `JSON.parse(element.textContent)`,** from a
  `<script type="application/json" id="…">`. Write any value a person typed into
  the page with `textContent`, never `innerHTML`. The comment name list in
  `comments/_form.html.erb` is the example.
- Cover it with a spec that puts `</script>` in a value and counts one
  `</script>` in the output. `Seo::ArticleStructuredData` and its spec are the
  worked example. For a whole page, require as many `</script>` as `<script`:
  cutting out one element up to its first `</script>` always finds one.
  "escapes a name in the names list" in `spec/requests/comments_spec.rb`.
