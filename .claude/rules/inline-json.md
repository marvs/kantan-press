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
- Cover it with a spec that puts `</script>` in a value and counts one
  `</script>` in the output. `Seo::ArticleStructuredData` and its spec are the
  worked example.
