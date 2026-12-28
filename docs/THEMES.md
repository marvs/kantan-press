# Writing a theme for Kantan Press

A theme controls how the public site looks. It cannot touch the admin, the
editor, or the Atom feed.

Themes are written in [Liquid](https://shopify.github.io/liquid/), which is a
sandbox. A theme can only read what it is handed, so a theme downloaded from a
stranger **cannot run Ruby, read the database, or reach your storage
credentials**. That is the whole reason Liquid is used here rather than ERB.

## Package layout

```
my-theme/
├── theme.json                 required — manifest and settings schema
├── screenshot.svg             optional — also .png, .jpg or .webp
├── assets/
│   ├── theme.css
│   ├── theme.js
│   └── fonts/…
└── templates/
    ├── layout.liquid          required
    ├── index.liquid           required
    ├── post.liquid            required
    ├── page.liquid            optional — falls back to post.liquid
    ├── archive.liquid         optional — falls back to index.liquid
    └── search.liquid          optional — falls back to archive.liquid
```

The fallbacks chain, and `index.liquid` is required, so a theme that ships none
of the optional templates still renders every page. A theme written before
search existed renders results through `archive.liquid` without changing a
line.

Zip that directory and upload it at **Admin → Themes**. A single wrapper
directory is fine, so a zip downloaded straight from GitHub works.

Themes that ship with the app live in `themes/`; uploaded ones are extracted to
`storage/themes/`, which is on the persistent volume. A built-in theme always
wins a slug collision, so an upload can never shadow one.

## theme.json

```json
{
  "name": "Independent",
  "slug": "independent",
  "version": "1.0.0",
  "author": "Kantan Press",
  "author_url": "https://example.com",
  "description": "One sentence about the theme.",
  "kantan_theme_api": 1,
  "settings": [
    { "key": "accent_color", "type": "color", "label": "Accent colour", "default": "#57ad68" }
  ]
}
```

`slug` must match the directory name and be lowercase letters, numbers and
dashes. `kantan_theme_api` must be `1`.

The screenshot sits at the **theme root**, not in `assets/`, and is served at
`/themes/<slug>/screenshot` — the assets route only ever resolves paths inside
`assets/`.

### Settings

Each entry becomes a field on the theme's settings page, and the values arrive
in templates as `{{ settings.<key> }}`. Three types are supported:

| Type | Renders as | Validation |
|---|---|---|
| `color` | A colour picker, with a swatch for each entry in `options` | Must be `#rrggbb` |
| `select` | Up to four `options` side by side, more as a dropdown; needs an `options` array | Must be one of the declared options |
| `boolean` | A checkbox | Coerced to true/false |

`options` entries are `{ "value": …, "label": … }` pairs, or bare strings. On a
`color` they are suggestions, and the picker still gives any other colour. Give
each one a label: it is the name of the swatch.

```json
{
  "key": "accent_color", "type": "color", "label": "Accent colour", "default": "#57ad68",
  "options": [
    { "value": "#57ad68", "label": "Green" },
    { "value": "#3f7fc4", "label": "Blue" }
  ]
}
```

The settings page shows the site beside the form, with the values in the form,
before anything is saved. It has the home page and one post. A setting that shows
on one of them only names it: `"preview": "post"` or `"preview": "home"`. A change
to that setting then opens that page.

**No script runs in the preview,** because a theme can be previewed before anyone
decides to trust it. What your `theme.js` adds to a page is missing there, so give
the page a sensible look without it. Links and forms do nothing. A template that
does not render shows its error in place of the page.

A value that fails validation is refused, and a key the theme did not declare is
rejected rather than stored. That matters because these values are interpolated
straight into CSS by your layout — the schema is what makes that safe.

## Escaping — read this before writing a template

**Liquid does not escape output.** Jekyll and Shopify leave escaping to the
theme author; Kantan Press does not, because a theme that forgets `| escape`
would turn an imported WordPress post title into stored XSS.

So:

- **Text fields come back already escaped.** Write `{{ post.title }}`. Do *not*
  add `| escape` — that would escape it twice and the reader would see the
  entity.
- **Raw HTML is only reachable through a field ending in `_html`**, so emitting
  it is always deliberate: `{{ post.body_html }}`, `{{ comment.content_html }}`.

## Objects

Every template gets `site`, `settings`, `theme` and `page`.

### `site`

| Field | |
|---|---|
| `site.title`, `site.description` | From `KANTAN_SITE_TITLE` / `KANTAN_SITE_DESCRIPTION` |
| `site.url`, `site.feed_url` | |
| `site.search_url` | Where a search form posts. On every template, so the field can go in the masthead, the footer, or nowhere |
| `site.favicon_url`, `site.favicon_type` | The site's icon and its MIME type, for `<link rel="icon">`. A theme **renders** the favicon but cannot set one — an admin uploads it, so installing a theme never changes a site's icon |
| `site.categories`, `site.tags` | Alphabetical, and **only terms with something published in them** — a nav link to an empty archive is a dead end, and WordPress hides empty terms from `wp_list_categories` for the same reason. Each has `name`, `slug`, `url`, `post_count` |
| `site.pages` | Published pages, by title |

### `page`

Head metadata, computed by the app so a theme cannot get canonical URLs wrong:
`page.title`, `page.description`, `page.canonical_url`, `page.image_url`,
`page.kind` (`article` or `website`), `page.robots`, `page.published_time`.
Optional ones are nil when absent, so `{% if page.image_url %}` works.

`page.published_time` is the publish time of a post or page, in ISO 8601 UTC
(`2026-07-30T14:47:00Z`), for `<meta property="article:published_time">`. It is
nil on the home page and on archives.

`page.robots` is set only where the app wants a `<meta name="robots">` — search
results, which should not be indexed. Emit it in `layout.liquid`:

```liquid
{%- if page.robots != blank %}
<meta name="robots" content="{{ page.robots }}">
{%- endif %}
```

### `post`

Given to `post.liquid` and `page.liquid`, and looped over as `posts` in
`index.liquid` and `archive.liquid`.

| Field | |
|---|---|
| `post.title`, `post.slug`, `post.url` | |
| `post.body_html` | **Raw.** The stored block markup, with oEmbed URLs resolved |
| `post.excerpt` | Escaped plain text |
| `post.excerpt_html` | **Raw.** The hand-written excerpt if there is one |
| `post.published_at`, `post.updated_at` | Times in the site's time zone — use the `date` filter |
| `post.word_count` | Integer |
| `post.author_name` | The author's display name from Admin → Profile, else the part of their email before the `@`. Never the whole address. May be blank on imported posts |
| `post.categories`, `post.tags` | Each has `name`, `slug`, `url` |
| `post.featured_image` | Nil unless the image is stored; else `url`, `alt`, `title`, `caption`, `width`, `height` |
| `post.related_posts` | Up to two published posts to read next, each with the fields in this table. The ones that share the most categories and tags with this post come first, then the nearest in date. It is a query of its own, so print it on the post's own page, not for every post in a list |
| `post.comments`, `post.comment_count` | Approved comments only, never a held comment or one in the Trash. In thread order: each reply comes straight after the comment it answers |
| `post.comment_form_html` | **Raw.** The comment form, rendered by the app. Nil on a page, in a list, and while comments are closed. See [Comments](#comments) |
| `post.page` | True for a page |

### `comment`

| Field | |
|---|---|
| `comment.id` | For an anchor: the app sends a reader to `#comment-<id>` after their comment is posted |
| `comment.author_name` | Escaped. "Anonymous" when an imported comment has none |
| `comment.author_url` | Escaped, and empty unless http/https |
| `comment.content_html` | **Sanitized** — the one field the public wrote |
| `comment.published_at` | A time in the site's time zone, as on a post |
| `comment.initials` | Escaped. For an avatar: the first letters of the first and last words of the name, upper case. "A" for a comment with no name |
| `comment.avatar_hue` | An integer from 0 to 359, taken from the name. The same name always gets the same hue. Put it in a style attribute: `style="--hue: {{ comment.avatar_hue }}"` |
| `comment.reply` | True when the comment shows under the one it answers. Indent it. A reply whose parent is hidden shows at the top level, with `reply` false |
| `comment.reply_url` | Where a Reply link goes: the post, `?replytocom=<id>`, and `#comment-<id>`. Nil while comments are closed |

### Comments

Readers write a comment with a name and the text. Cloudflare Turnstile checks
each one, and the owner chooses in **Admin → Settings** whether it shows at once
or waits for approval.

**The app renders the form; the theme only prints it.** `post.comment_form_html`
carries a "Leave a comment" button, a dialog with the CSRF token, the fields and
the Turnstile widget, the scripts for both, and the "thanks" banner after a
submit. Until the reader opens the dialog, only the button and the banner show.
Put it in the comments header, beside the count:

```liquid
{% if post.comment_count > 0 or post.comment_form_html %}
  <section class="comments" id="comments">
    <header class="comments__header">
      <h2>
        {%- if post.comment_count > 0 -%}
          {{ post.comment_count }} comment{% unless post.comment_count == 1 %}s{% endunless %}
        {%- else -%}
          Comments
        {%- endif -%}
      </h2>
      {{ post.comment_form_html }}
    </header>

    {% for comment in post.comments %}
      <article class="comment{% if comment.reply %} is-reply{% endif %}" id="comment-{{ comment.id }}">
        <span class="comment__avatar" style="--hue: {{ comment.avatar_hue }}" aria-hidden="true">{{ comment.initials }}</span>
        <strong>{{ comment.author_name }}</strong>
        {{ comment.content_html }}
        {% if comment.reply_url %}
          <a href="{{ comment.reply_url }}" rel="nofollow">Reply</a>
        {% endif %}
      </article>
    {% endfor %}
  </section>
{% endif %}
```

Give the form's wrapper `display: contents` in your stylesheet:

```css
.comment-respond { display: contents; }
.comments__header { display: flex; flex-wrap: wrap; justify-content: space-between; }
.comment-respond__notice { flex-basis: 100%; }
```

The wrapper then has no box of its own. The button becomes an item of your header
row, beside the count, and the banner wraps to a row of its own. Without that
rule, the button and the banner stack where you printed the field. For the same
reason the app never sends a reader to `#respond`: it sends them to
`#comment-notice` (the banner) or `#comment-<id>` (their comment).

A theme that does not print `post.comment_form_html` has no comment form.
Readers cannot comment on that site, and nothing else breaks.

The form's markup uses these classes, for your stylesheet:

| Class | What it is |
|---|---|
| `comment-respond` | The wrapper, `id="respond"` |
| `comment-respond__open` | The "Leave a comment" button. It starts with `hidden`, and the script shows it. If you give it a `display`, also add `.comment-respond__open[hidden] { display: none; }`: any `display` value beats the browser's own rule for `hidden` |
| `comment-respond__noscript` | The note in `<noscript>`: a reader with JavaScript off cannot pass the Turnstile check |
| `comment-respond__notice` | The "thanks" banner, `id="comment-notice"` |
| `comment-dialog` | The `<dialog>`. Style the panel on `comment-dialog__inner`, not here: a click on the dialog element itself is a click on the dimmed background, and closes it |
| `comment-dialog__inner`, `comment-dialog__header`, `comment-dialog__title`, `comment-dialog__close` (×), `comment-dialog__errors` | The panel and its parts |
| `comment-form`, `comment-form__field`, `comment-form__check` (the Turnstile box), `comment-form__actions`, `comment-form__cancel`, `comment-form__submit` | The form |

The Independent theme's `theme.css` has a worked set, with the thread line and
the avatars.

The dialog closes on Esc, ×, Cancel and a click on the background, and keeps
what the reader typed. It opens by itself after a refused submit, to show the
errors.

`reply_url` is the post with that comment chosen (`?replytocom=<id>`,
WordPress's own parameter). The app's script catches a click on any link with
`replytocom=` in its `href` and opens the dialog as "Reply to <name>", so your
Reply link needs no script of its own. Opened without the script, as an old link
from the WordPress site, the URL shows the post at that comment with the dialog
open. Keep `rel="nofollow"` on the link, so search engines do not crawl one copy
of the post per comment.

### Previews

The Preview button in the post editor renders `post.liquid` or `page.liquid` with
edits that are not saved. A theme needs nothing special for it, but some fields
differ from the live page:

| Field | In a preview |
|---|---|
| `post.id` | Nil: the post may not exist yet |
| `post.featured_image.url` | A `data:` URL when the author has just picked the file, so do not add a query string or a size to it |
| `post.comments`, `post.comment_form_html` | Empty and nil |
| `post.related_posts` | Empty |
| `page.title` | Starts with "Preview: " |
| `page.description`, `page.canonical_url`, `page.image_url`, `page.published_time` | Nil: a preview has no public address |

### `pagination`

Given to `index.liquid`, `archive.liquid` and `search.liquid`. On all three,
`posts` is one page of the list: as many posts as the owner sets in **Admin →
Settings**. `pagination` links to the pages on either side of it.

`pagination.current_page`, `total_pages`, `previous_url`, `next_url`. The urls
are nil at the ends.

```liquid
{% if pagination.total_pages > 1 %}
  <nav aria-label="Pagination">
    Page {{ pagination.current_page }} of {{ pagination.total_pages }}
    {% if pagination.previous_url %}<a href="{{ pagination.previous_url }}">Newer posts</a>{% endif %}
    {% if pagination.next_url %}<a href="{{ pagination.next_url }}">Older posts</a>{% endif %}
  </nav>
{% endif %}
```

**Print these links in `archive.liquid` too.** An archive once listed all of its
posts on one page. If your `archive.liquid` prints no links, readers see only
the newest page of a long category.

### `archive`

Given to `archive.liquid`, for a category, a tag or a month, and to
`search.liquid`.

| Field | |
|---|---|
| `archive.title`, `archive.description` | Escaped, like every other text field, so write `{{ archive.title }}` without `\| escape` |
| `archive.kind` | `category`, `tag`, `month` or `search` |
| `archive.total_count` | How many posts the archive has, across every page |
| `archive.year`, `archive.month` | On a month only. Numbers, for `{{ archive.year \| archive_url: archive.month }}` |

### `search`

Given to `search.liquid`, along with `posts` and `pagination`. The results page
also gets an `archive` object, which is what lets a theme with no
`search.liquid` fall back to `archive.liquid` and still show a heading.

| Field | |
|---|---|
| `search.query` | What the reader typed, **escaped** — write `{{ search.query }}` into the field's `value` |
| `search.performed` | False before anything has been searched for, so the page can prompt rather than say nothing matched |
| `search.total_count` | How many articles matched, across every page |

A search is a plain GET form, so it works with JavaScript turned off:

```liquid
<form action="{{ site.search_url }}" method="get" role="search">
  <input type="search" name="q" value="{{ search.query }}">
  <button type="submit">Search</button>
</form>
```

Titles and body text are searched; categories, tags and pages are not. The body
is matched as readable text, so a query never matches the block markup around
it.

## Filters

On top of Liquid's own (`date`, `escape`, `strip_html`, `truncate`, …):

| Filter | |
|---|---|
| `{{ 'theme.css' \| asset_url }}` | URL for a file in `assets/`, with a cache-busting `?v=`. Empty if the theme does not ship it |
| `{{ slug \| post_url }}` | `/slug/` |
| `{{ slug \| category_url }}`, `{{ slug \| tag_url }}` | `/category/slug/`, `/tag/slug/` |
| `{{ year \| archive_url: month }}` | `/2026/07/`, with a two-digit month |
| `{{ 1337 \| number_with_delimiter }}` | `1,337` |
| `{{ 'now' \| date: '%Y' }}` | Liquid's own filter. `now` is the time in the site's time zone |

Post and archive URLs end with a slash, as WordPress wrote them. The form
without the slash is a 301 to it. Build links with these filters or with
`post.url`, `category.url` and `tag.url`, never by hand, or every visit to the link costs
a redirect.

## Templates

`layout.liquid` wraps every page and must emit the whole document, `<!DOCTYPE
html>` included. The rendered page goes where you put `{{ content_for_layout }}`.

The layout is handed the same objects as the template inside it, so it can tell
one kind of page from another: `{% if post %}` is true on a post or a page,
`{% if archive %}` on an archive or a search, and neither on the home page.

Write the closing `</head>` tag out, even though HTML lets you leave it off. The
app puts two things just before it: the site's Google Analytics tag, and on a
post its structured data (a `<script type="application/ld+json">` that tells
search engines the page is an article). A layout without `</head>` gets
neither. Do not add your own of either, or visits are counted twice and the
post is described twice.

Everything else renders inside it. Assets are referenced with `asset_url`;
relative URLs inside a stylesheet (`url(fonts/x.woff2)`) resolve correctly
because the stylesheet is served from `assets/`.

## Limits worth knowing

- **No partials yet.** `{% render %}` and `{% include %}` have no file system
  wired up, so shared markup is duplicated between templates for now.
- **Settings types are `color`, `select` and `boolean`.** `text` and `number`
  are not implemented; adding one is a change to `Themes::Setting::TYPES` and
  the `_setting_field` partial.
- **Only `.css .js .map`, font, and image extensions are served** from
  `assets/`. `.liquid` and `.json` deliberately are not, so a theme cannot serve
  its own source.
- **Every asset is served under `default-src 'none'; sandbox`.** An SVG opened
  as a document would otherwise run its own `<script>` on the site's origin.
  This does not affect SVGs used in `<img>`, CSS, JS or fonts.
- Renders are subject to Liquid's resource limits, so a runaway loop aborts
  rather than taking the box down. Text that you `assign` or `capture` counts
  towards them by its size, so never copy `post.body_html` into a variable: a
  long post would go over.
- **The headings in a post have no ids.** The app serves the stored markup as it
  is, so a list of the post's sections needs a script to add them. The
  Independent theme's `theme.js` has one.
- If a theme raises, production logs the error and falls back to the app's own
  ERB views, so a broken theme cannot take the site down. In development it
  raises, so you see it immediately.

## Styling imported content

Imported posts carry WordPress's own block classes (`wp-block-image`,
`alignwide`, `is-style-stripes`, …). WordPress ships those styles as part of its
themes, so **your theme must style them too** or imported posts lose their
layout. The Independent theme's `theme.css` has a worked set to copy.
