---
paths:
  - "app/lib/kantan_press/config.rb"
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
- **When a feature needs operator settings that are missing, the settings page
  says so.** The owner otherwise sees the feature missing and no reason. The
  Turnstile hint in `admin/settings/show.html.erb`.
- **Stub an operator setting that turns on an outside service to nil in
  `spec/rails_helper.rb`.** A spec turns it on with `receive_messages`, so no
  example reaches the service by accident. The Turnstile keys.
