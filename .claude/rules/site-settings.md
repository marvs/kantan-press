---
paths:
  - "app/lib/kantan_press/config.rb"
  - "app/lib/kantan_press/time_zones.rb"
  - "app/controllers/admin/settings_controller.rb"
  - "app/views/admin/settings/**/*.erb"
  - "spec/rails_helper.rb"
---

# Settings

`CLAUDE.md` ("Split configuration by who owns it") says which settings the admin
owns and which the operator owns. These rules add to it.

- **A yes/no site setting is a `form.check_box`,** which puts a hidden `"0"` before the
  box. Store `"1"` or `"0"`, never blank, and turn any other value into `"0"` in
  `Admin::SettingsController#submitted`. A stored `"0"` then wins over ENV, as
  the admin's choice must. Read it with `== "1"`.
  `KantanPress::Config.publish_new_comments?`.
- **A site setting that every page needs is checked where it is read, too.** ENV never goes
  through the form, and the next server can lack a name that this one knows. Fall back to a
  value that always works. `KantanPress::Config.time_zone`.
- **A select for a site setting starts with a blank choice that names the fallback:** "The
  server's own setting (UTC)". Give `field_with_note` its `choices:`, and refuse a value that is
  not one of them. The time zone in `admin/settings/show.html.erb`.
- **When a feature needs operator settings that are missing, the settings page
  says so.** The owner otherwise sees the feature missing and no reason. The
  Turnstile hint in `admin/settings/show.html.erb`.
- **Stub an operator setting that turns on an outside service to nil in
  `spec/rails_helper.rb`.** A spec turns it on with `receive_messages`, so no
  example reaches the service by accident. The Turnstile keys.
