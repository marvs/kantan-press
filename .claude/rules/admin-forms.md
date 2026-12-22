---
paths:
  - "app/views/admin/**/*.erb"
  - "app/controllers/admin/**/*.rb"
  - "app/services/posts/**/*.rb"
  - "app/javascript/**/*.js"
  - "spec/requests/admin/**/*.rb"
---

# Forms in the admin

The post form is the worked example: `admin/posts/_form.html.erb` and
`Admin::PostPreviewsController`. `.kantan-dev/docs/20261222_post_preview.md` explains it.

- **Never put `button_to` or `form_with` inside another form.** The browser drops the
  inner `<form>` tag and gives its hidden fields to the outer form. The outer form then
  sends a second `_method`: Turbo reads the first one, and a plain submit uses the last.
  Put the second form after the first, give it an id, and name that id in the button's
  `form` attribute. The `delete-post` form.
- **Test which fields a form sends with `Nokogiri::HTML5(response.body)`.** It drops an
  inner form as a browser does. A string match on the body sees nothing wrong. "the edit
  form's submit buttons" in `spec/requests/admin/posts_spec.rb`.
- **A button that sends its form to a second address (`formaction`) needs the
  session-wide token:** `form_with …, authenticity_token: form_authenticity_token`. Rails'
  default token is valid only for the form's own address and method.
- **A button that opens another tab needs `formtarget` and `data-turbo="false"`.** Give
  the button `name="_method"` with its own verb, or the form's `patch` goes with it.
  `admin/posts/_preview_button.html.erb`.
- **The first submit button in the HTML is the one that Enter presses.** Keep Save first,
  and set the visible order with CSS `order`. `.post-toolbar__save`.
- **To show a record with unsaved changes, build a new record. Never assign to the saved
  one.** On a saved record, `category_ids=` and `tags <<` write at once, without `save`.
  Mark the new record `readonly!`, and test it with a snapshot of every table.
  `Posts::BuildPreview`.
- **Save a form that sets associations inside one transaction, and roll it back when the
  save is refused.** The same early write otherwise changes the live record behind a "not
  saved" message. Keep an upload outside: the transaction holds SQLite's one write lock.
  Test that a refusal changes nothing. `Posts::Save`.
- **A script that sets up the form listens for `DOMContentLoaded`, `turbo:load` and
  `turbo:render`.** After a refused save (422), Turbo fires only `turbo:render`. Without
  it, the form comes back with no editor and a drawer that does not open. Guard against a
  second setup. `app/javascript/block_editor.js`.
- **An action that answers with the HTML it receives keeps the sign-in and the CSRF check,
  and never renders from a GET.** Without them, another site can run a script as the
  admin. `Admin::PostPreviewsController`.
