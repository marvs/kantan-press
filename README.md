# Kantan Press

**Escape WordPress bloat without rewriting your content or breaking your links.**

Kantan Press is a lightweight, self-hosted blog engine built on Rails 8.1 and SQLite. Import your WordPress XML export, mirror your images to S3 or R2, and keep every existing URL alive—all while continuing to write in the familiar Gutenberg block editor.

* **Zero migration headaches:** Keeps your original WordPress block markup, slugs, and `/?p=123` redirects intact.
* **Modern, minimal stack:** Runs on Rails 8.1 + SQLite with **no JavaScript build step**.
* **Single-command deploys:** Ships to any VPS out of the box with Kamal.

## Features

- Imports posts, pages, categories, tags, comments and images from a WordPress
  export file
- Gutenberg block editor with image uploads, autosave, and a preview of unsaved
  edits in your theme
- Media storage on Cloudflare R2, AWS S3, DigitalOcean Spaces or any other
  S3-compatible service
- Themes written in Liquid, installed from a zip file
- Search, category, tag and monthly archives, an Atom feed and a sitemap
- Scheduled posts
- Optional Google Analytics
- Reader comments and replies, protected by Cloudflare Turnstile and held for
  approval by default. A trashed comment waits in the Trash until you delete it.
- No JavaScript build step

See [Limitations](#limitations) for what it doesn't do.

## Getting started

You need Ruby 4.0.10 (see `.ruby-version`) and SQLite.

```bash
git clone https://github.com/marvs/kantan-press.git
cd kantan-press
bin/setup
```

`bin/setup` installs the gems, creates the database and starts the server at
<http://localhost:3000>. The first run also creates an admin user,
`admin@example.com`, and prints its password. To choose your own, put
`KANTAN_ADMIN_EMAIL` and `KANTAN_ADMIN_PASSWORD` in a `.env` file before you run
it.

Sign in at `/login`. You can change the email address, password and display name
under **Admin → Profile**. There is no password reset by email, so keep the
password somewhere safe.

After the first run, start the server with `bin/dev`.

No configuration is needed for local development. Images are saved to
`public/media`.

## Importing from WordPress

1. In WordPress, go to **Tools → Export**, choose **All content** and download
   the file.
2. In Kantan Press, go to **Admin → Settings** and choose the time zone of the old
   site. Otherwise some posts show the day before or after. WordPress has it under
   **Settings → General**.
3. Go to **Admin → Import** and upload the file.

The import creates the posts first, then downloads each image from the old site
in a background job. Keep the old site online until the images are done. The
import page shows progress, and **Admin → Media** lists failures and can retry
them.

If you plan to store media on S3, set it up before importing, because the media
address is written into the posts. See [Media storage](#media-storage).

You can import the same file again. Existing posts are matched by their WordPress
ID and updated, which **overwrites any edits you made to them** in Kantan Press.

### What gets imported

| Content | Result |
|---|---|
| Posts and pages | Imported with their markup unchanged, apart from image addresses and links to the old site. All are credited to the first user. |
| Status | Published posts stay published. Drafts, pending, private and scheduled posts become drafts. |
| Categories and tags | Imported, including nested categories |
| Comments | Imported with replies and approval status. A comment in the WordPress Trash goes into the Trash, with its replies. |
| Images | Every attachment, plus any resized copy that a post uses. Files keep their `wp-content/uploads/…` path. |
| Featured images | Kept |
| Old URLs | Redirected with a 301 if the address changed. `/?p=123` links also work. |
| Links between posts | Changed to local paths such as `/my-post/` |
| Revisions, menus, custom post types | Skipped |

### Command-line tasks

| Command | What it does |
|---|---|
| `bin/rails "wordpress:import[export.xml]"` | Imports a file that is already on the server |
| `bin/rails wordpress:media_status` | Counts stored, pending and failed images |
| `bin/rails wordpress:retry_media` | Queues every image that isn't stored yet |
| `bin/rails wordpress:verify_media` | Checks that stored images still exist. Add `[reset]` to mark missing ones for download. |
| `bin/rails wordpress:rewrite_links` | Lists posts that link to the old domain. Add `[apply]` to fix them. |
| `bin/rails kantan:storage_check` | Tests the media storage settings with a real upload |

`wordpress:import` and `wordpress:retry_media` only queue the image downloads. In
production the app picks them up. In development jobs run inside the server
process, so a download queued from the command line is lost when the command
exits. Use the admin there instead.

### Moving to a new domain

1. Redirect the old domain to the new one with a 301 that keeps the path. Do this
   at your DNS provider or CDN, after the images have been downloaded.
2. Submit `https://your-new-domain/sitemap.xml` to Google Search Console.

Links between posts don't include a domain, so they need no changes. If you
imported with an early version, run `wordpress:rewrite_links` to check for
leftovers. It needs `KANTAN_LEGACY_SITE_URL`.

## Configuration

Settings come from environment variables or from Rails credentials under
`kantan_press:`. Environment variables take priority.

| Variable | Description |
|---|---|
| `KANTAN_SITE_TITLE` | Site name. Defaults to "Kantan Press". * |
| `KANTAN_SITE_DESCRIPTION` | Tagline. * |
| `KANTAN_TIME_ZONE` | Time zone of the site, such as `Asia/Manila`. Dates are shown and publish times are typed in it. Defaults to `UTC`. * |
| `KANTAN_GOOGLE_ANALYTICS_ID` | GA4 measurement ID, such as `G-XXXXXXXXXX`. * |
| `KANTAN_PUBLISH_NEW_COMMENTS` | `1` shows a reader's comment at once. Anything else holds it for approval, which is the default. * |
| `KANTAN_TURNSTILE_SITE_KEY` | Cloudflare Turnstile site key for the comment form. Public: it goes into the page. |
| `KANTAN_TURNSTILE_SECRET_KEY` | Turnstile secret key. Posts show no comment form until both Turnstile keys are set. |
| `KANTAN_MEDIA_BASE_URL` | Public address of your media, such as `https://cdn.example.com` |
| `KANTAN_LEGACY_SITE_URL` | Address of the old site, including `https://`. The importer reads it from the export file if unset. |
| `KANTAN_STORAGE_BACKEND` | `disk` or `s3`. Uses `s3` if all the S3 settings are present. |
| `KANTAN_S3_ENDPOINT` | For R2, `https://<account-id>.r2.cloudflarestorage.com` |
| `KANTAN_S3_BUCKET` | Bucket name |
| `KANTAN_S3_ACCESS_KEY_ID` | Access key |
| `KANTAN_S3_SECRET_ACCESS_KEY` | Secret key |
| `KANTAN_S3_REGION` | Defaults to `auto`, which is right for R2. S3 and Spaces need the real region. |
| `KANTAN_ADMIN_EMAIL` | Email for the first admin user. Environment only. |
| `KANTAN_ADMIN_PASSWORD` | Password for the first admin user. Generated if unset. Environment only. |

\* Can also be set under **Admin → Settings**, along with the number of posts per
page and the favicon. A value saved there overrides the environment variable and
takes effect without a deploy.

`.env.example` lists the same variables, filled in for S3. If you copy it for
local development, remove the media and S3 settings.

### Media storage

Production needs S3-compatible storage. The `disk` option writes to
`public/media` inside the container, which is replaced on every deploy.

Set `KANTAN_MEDIA_BASE_URL` to a domain you control that points at the bucket, not
to the bucket's own endpoint. The address is written into every post, so with your
own domain you can change providers later without editing them.

Run `bin/rails kantan:storage_check` before importing to confirm that it works.

### Google Analytics

When a measurement ID is set, the tracking script is added to public pages. It is
left out of the admin, the sign-in page and any page you view while signed in, so
check it in a private window. Kantan Press doesn't include a cookie consent
banner.

## Deployment

Kantan Press deploys with [Kamal](https://kamal-deploy.org). You need Docker on
your machine and a server you can reach over SSH.

1. Create your own credentials. The file in this repository is encrypted with a
   key you don't have.

   ```bash
   rm config/credentials.yml.enc
   bin/rails credentials:edit
   ```

   This creates `config/master.key`. Back it up and don't commit it.

2. Create `config/deploy.production.yml` with your server address, domain and
   `KANTAN_*` settings. Kamal merges it over `config/deploy.yml`, and Git ignores
   it. The app expects HTTPS, so set `ssl: true` or provide a certificate:

   ```yaml
   servers:
     web:
       - 203.0.113.10

   proxy:
     host: blog.example.com
     ssl: true

   env:
     clear:
       KANTAN_MEDIA_BASE_URL: https://cdn.example.com
       KANTAN_LEGACY_SITE_URL: https://old-blog.example.com
       KANTAN_S3_ENDPOINT: https://<account-id>.r2.cloudflarestorage.com
       KANTAN_S3_BUCKET: my-blog
       KANTAN_TURNSTILE_SITE_KEY: 0x4AAAAAAA...   # for the comment form
   ```

3. Copy `.kamal/secrets` to `.kamal/secrets.production`, which Git also ignores.
   By default it reads the S3 keys and the Turnstile secret key from your shell.

4. Commit your changes, then deploy. Kamal builds from the last commit.

   ```bash
   bin/kamal setup -d production     # first time
   bin/kamal deploy -d production    # after that
   ```

The first boot creates the admin user and writes the password to the log:

```bash
bin/kamal app logs -d production --grep password:
```

To run a task on the server:

```bash
bin/kamal app exec -d production --reuse "bin/rails wordpress:media_status"
```

The databases, uploaded themes and favicon live in the `kantan_press_storage`
Docker volume. Back it up.

## Themes

Themes control the public site and are managed under **Admin → Themes**. A theme is
a folder of [Liquid](https://shopify.github.io/liquid/) templates and assets with a
`theme.json` file. To install one, upload it as a zip.

Templates run in Liquid's sandbox, so a theme can't run Ruby or read your database
or credentials. It can still include JavaScript that runs in your visitors'
browsers, so only install themes you trust. If a theme fails to render in
production, the app logs the error and shows a plain built-in version of the page.

The default theme, Independent, is based on Independent Publisher by Raam Dev. The
home page leads with the newest post. Posts have a full-width cover image, a single
reading column and a list of their sections. Its settings are the accent color, cover
height, word count and body font.

To write your own, see [docs/THEMES.md](docs/THEMES.md).

## How posts are stored

WordPress saves a post as HTML, with comments marking where each block starts and
ends:

```html
<!-- wp:paragraph -->
<p>Hello.</p>
<!-- /wp:paragraph -->
```

Kantan Press stores that text as it is, in one column. Browsers ignore the
comments, so a post can be sent to the page without converting it first. The one
exception is YouTube embeds, which WordPress stores as a bare link and Kantan Press
turns into a player when the page is rendered.

The editor reads and writes the same format, so blocks you don't touch stay as they
were.

What you type is autosaved separately. A published post changes only when you save
it, and the editor opens with your unsaved changes until then.

## Limitations

- Comments have a name and a text only: no email and no website. No email tells
  you when one is waiting: the **Comments** link in the admin shows how many are
  held. Pages take no new comments.
- Every user is an admin, and there is no screen for adding users.
- There are no revisions. Saving a post replaces the text it had before.
- Classic editor posts are shown exactly as WordPress stored them. WordPress adds
  paragraph tags and expands shortcodes such as `[caption]` when it displays a
  post, and Kantan Press does neither, so some older posts may need editing.
- Only YouTube embeds become players. Other embeds show as a link address.
- Images are served at one size. WordPress adds responsive sizes when it displays a
  page, so they aren't in the export.
- Search finds posts whose title or text contains every word typed, newest first.
  There is no relevance ranking, and pages aren't searched.
- Themes can't have widget areas or share partial templates.

## Development

```bash
bundle exec rspec
bundle exec rubocop
bundle exec brakeman
```

The specs don't use the network. GitHub Actions runs all three on every pull
request, along with the dependency audits.

| Path | Contents |
|---|---|
| `app/services/wordpress/` | Export parser, importer, image downloads, link rewriting |
| `app/services/object_store/` | Disk and S3 storage |
| `app/services/themes/` | Theme installation and rendering |
| `app/lib/kantan_press/config.rb` | All configuration |
| `themes/independent/` | The default theme |
| `vendor/editor/` | Prebuilt block editor |

The editor is Automattic's
[isolated-block-editor](https://github.com/Automattic/isolated-block-editor),
committed as a prebuilt file. Node is only needed to update it, and
[vendor/editor/README.md](vendor/editor/README.md) explains how.

Bug reports and pull requests are welcome on
[GitHub](https://github.com/marvs/kantan-press/issues).

## License

Kantan Press is released under the [MIT License](LICENSE). Some bundled parts have
their own licenses:

- The block editor in `vendor/editor/` and the Independent theme are GPL-2.0-or-later.
- React, also in `vendor/editor/`, is MIT.
- The PT Sans and PT Serif fonts in `themes/independent/assets/fonts/` are under the
  SIL Open Font License.
