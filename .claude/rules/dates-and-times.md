---
paths:
  - "app/controllers/**/*.rb"
  - "app/helpers/**/*.rb"
  - "app/jobs/**/*.rb"
  - "app/models/**/*.rb"
  - "app/services/**/*.rb"
  - "app/views/**/*.erb"
  - "app/views/**/*.builder"
  - "lib/tasks/**/*.rake"
  - "themes/**/*.liquid"
---

# Dates and times

The database keeps moments, in UTC. The owner chooses the site's time zone under Admin →
Settings. `.kantan-dev/docs/20261227_independent_redesign.md` ("Follow-up 4") explains it.

- **A request is in the site's time zone already:** `ApplicationController#use_site_time_zone`.
  `to_date`, `l`, `strftime`, `Time.current` and Liquid's `date` filter give the day of the
  site. Never use `Time.now` or `Date.today`. They go by the clock of the server.
- **A rake task has no request, and a job has the zone of whoever queued it.** A service that
  reads a date without a zone asks `KantanPress::Config.time_zone`.
  `Wordpress::WxrDocument#parse_time`.
- **Give a machine UTC:** `.utc.iso8601`. The structured data, the sitemap, `based_on` in the
  post editor.
- **SQLite knows only UTC.** A day or a month from its `strftime` can be another one than the
  page shows. Ask for a range of moments instead: `Post.in_month`. Where Ruby must agree with
  such SQL, use `.utc` there too: `MediaItem#month`.
- **A `datetime-local` field sends no zone.** Send the zone of the page along, read the text
  with `zone.iso8601`, and keep the moment in UTC. The owner can choose another zone while the
  page is open, and the post would move by hours. `Admin::PostParams#moment`.
- **Give a `datetime-local` field `step: "any"`.** A browser otherwise takes only whole minutes
  from the saved time on. For a post from 14:51:27 it refuses 9:00, and does not send the form.
  `admin/posts/_settings.html.erb`.
- **Test with a moment that has another day, month and year in that zone.** 17:30 UTC on
  December 31 is New Year's Day in Manila. `spec/requests/time_zone_spec.rb`.
