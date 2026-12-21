---
paths:
  - "app/models/**/*.rb"
  - "app/services/**/*.rb"
---

# Soft delete, and rows that form a tree

The comment Trash is the worked example: `Comment`, `app/services/comments/`, and
`.kantan-dev/docs/20261221_post_comments.md`.

- **Soft delete is a nullable `*_at` column with `kept` and `trashed` scopes.** Leave the
  other state columns as they are, so Restore needs no memory of the old state.
- **Put `kept` inside the scope that public queries already use** (`Comment.approved`),
  so no call site changes. Prove it: take `kept` out for one run and watch the public
  specs fail.
- **After `update_all` or `delete_all`, a loaded record is stale.** Check the state with
  a query (`Comment.trashed.exists?(id)`), never with the record's attribute.
- **Walk a `parent_id` tree one level per query, with a seen set.** Imported rows can
  form a loop. `Comments::Subtree`.
- **Restore undoes one action, not every action on the tree.** Give every row that one
  action moves the same `*_at` value: compute it once and pass it in (`at:`), never one
  `Time.current` per row. Restore walks down only through rows with that value
  (`Subtree.call(comment, within: …)`), so a row trashed earlier stays, and so does
  everything below it. `Comments::Restore`.
- **Delete a `parent_id` tree with one `delete_all` of every id.** SQLite checks the
  foreign key at the end of the statement, when every row is gone.
  `dependent: :destroy` recurses forever on a loop.
- **A rule about a whole tree must hold on every write path, the importer included.**
  "Every reply of a trashed comment is in the Trash" holds through the Trash button, the
  reader's form, Restore and `Wordpress::Importer#trash_comments`. Delete forever relies
  on it.
- **An import never undoes a choice the admin made here.** It moves a row into the Trash,
  never out of it.
