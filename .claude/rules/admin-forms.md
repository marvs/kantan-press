---
paths:
  - "app/views/admin/**/*.erb"
  - "app/controllers/admin/**/*.rb"
  - "app/controllers/concerns/admin/**/*.rb"
  - "app/models/post_autosave.rb"
  - "app/services/posts/**/*.rb"
  - "app/javascript/**/*.js"
  - "spec/requests/admin/**/*.rb"
---

# Forms in the admin

The post form is the worked example: `admin/posts/_form.html.erb` and
`Admin::PostPreviewsController`. `.kantan-dev/docs/20261222_post_preview.md` explains it,
and `20261227_independent_redesign.md` its layout ("Follow-up 2") and its autosave
("Follow-up 3").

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
  and set the visible order with CSS `order`. `.editor-bar__save`.
- **To show a record with unsaved changes, never assign its associations.** On a saved
  record, `category_ids=` and `tags=` write at once, without `save`. Build a new record
  (`Posts::BuildPreview`), or set the `target` of the association
  (`PostAutosave#apply_to`). Mark it `readonly!`, and test it with a snapshot of the
  database.
- **Save a form that sets associations inside one transaction, and roll it back when the
  save is refused.** The same early write otherwise changes the live record behind a "not
  saved" message. Keep an upload outside: the transaction holds SQLite's one write lock.
  Test that a refusal changes nothing. `Posts::Save`.
- **A script that sets up the form runs at once, and again on `turbo:load` and
  `turbo:render`.** It has `defer`, so the page is there. `DOMContentLoaded` comes only after
  the large bundle of the block editor, and the buttons are dead until then. After a refused
  save (422), Turbo fires only `turbo:render`. Without it, the form comes back with no editor
  and a settings panel that does not open. Guard against a second setup with a property
  (`form.isWired`), not an attribute: Turbo's copy of the page keeps attributes and loses
  listeners. `app/javascript/post_form.js`.
- **What an author types and does not save is a `PostAutosave`. The post changes only with a
  save.** A new field of the form goes into `Post::FORM_COLUMNS`. One that is not a column
  goes into `Posts::Autosave::KEPT` and `PostAutosave#apply_to`. The autosave leaves out any
  other field.
- **A page that writes on its own says which version it knows, and the server refuses an
  older page with a 409.** The same post can be open in another tab or on a phone, and the
  older page would write over the newer text. `PostAutosave.known_to`.
- **A page can stay open during a deploy, and then it sends the old form.** When a new field says
  how to read another one, a form without it means what the old page showed. A form with no
  `time_zone` is in UTC, as every page was before. `Admin::PostParams#moment`.
- **A script that calls the admin sends `Accept: application/json`.** Signed out, it gets a
  401 then. Without the header, `fetch` follows the redirect, and the sign-in page comes back
  with "200 OK". `Admin::BaseController#request_authentication`.
- **An answer that runs beside the page writes no session cookie.** The notice after a save is
  in that cookie. An answer that arrives in the middle of the save puts the older session back,
  and "Post saved." never shows. `Admin::BaseController#beside_the_page?` knows the request of a
  script (JSON) and a page that Turbo asks for in advance. The controller of a page in a frame
  overrides it: `Admin::ThemePreviewsController`.
- **A file that is on its way is an unsaved change.** A save waits for it, and a link asks
  first. `form.uploads` counts the images in the text: `mediaUpload` in `block_editor.js`. The
  file of the featured image stays in its field until the library has it: `media_picker.js`.
- **A page that opens with text from the server has `before_action :no_store` when that text
  changes while the page is open.** The Back button otherwise shows the page as the browser
  stored it, with the older text. `Admin::PostsController`.
- **To do something before Turbo sends a form, hold it in `turbo:before-fetch-request`:**
  `preventDefault()`, then `event.detail.resume()`. In `turbo:before-fetch-response`,
  `preventDefault()` keeps the page when the answer is an error page.
  `app/javascript/post_autosave.js`.
- **An action that answers with the HTML it receives keeps the sign-in and the CSRF check,
  and never renders from a GET.** Without them, another site can run a script as the
  admin. `Admin::PostPreviewsController`.
- **After a refused save, what the page says of the record comes from the database.** The
  record in memory holds what was typed. The status, "View" and the delete question read
  `Post#as_saved`.
- **A text field that holds a list gives the same list back when nobody changed it.** An
  imported tag can have a comma in its name, and a save would split it. Compare the line
  with the record's own line first. `Post#tags_named`.
- **A form with no record behind it gets its fields from `field_with_note`:** the name, the
  field, and one line that is the hint or the error, joined with `aria-describedby`. Group
  them in a `.section`. The reasons for a refused save go in `admin/shared/_errors`.
- **Show an error from a service with `as_sentence`.** A service words it as Rails does, with
  no capital and no full stop. The method keeps the case of a file name.
- **Write admin CSS for classes, never for a bare element.** The block editor is on these
  pages too. The layout loads `admin.css` last, after the editor's own stylesheets.
- **The vendored block editor leaves out parts of WordPress:** `content.css`, the list of
  notices, the oEmbed address. Something odd in the editor is often a missing rule. See if
  the last commit does the same, then add the rule at the end of `admin.css`. Say an error
  with `window.alert`. The Spacer once covered every block after it.
- **A notice on the way into the editor, or out of it, needs `flash.keep`.** Turbo fetches
  the next page, finds other stylesheets, and loads it again in full.
  `Admin::PostsController#keep_notice_for_the_second_load`.
