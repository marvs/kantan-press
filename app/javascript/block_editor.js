// Attaches the Gutenberg block editor to the post form's content field.
//
// The heavy lifting is in the vendored isolated-block-editor bundle, which
// exposes wp.attachEditor(textarea, settings). It reads the textarea's value,
// parses it as block markup (or runs classic HTML through rawHandler), and
// writes serialised block markup back to the textarea on every change — so the
// surrounding Rails form still submits normally, with no JS on the save path.

(function () {
  "use strict";

  function csrfToken() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.content : "";
  }

  // Gutenberg's media upload contract: a FileList plus two callbacks. Each file
  // is POSTed to Rails, which pushes it to the object store and returns a
  // record the image block understands.
  //
  // Until then the text has an empty place for the image, and a save would keep
  // that. So form.uploads counts them: post_autosave.js waits for the last one.
  function mediaUpload(options) {
    var files = Array.prototype.slice.call(options.filesList || []);
    var textarea = document.getElementById("post_content");
    var form = textarea.form;

    files.forEach(function (file) {
      var body = new FormData();
      body.append("file", file);
      form.uploads = (form.uploads || 0) + 1;

      fetch("/admin/media_items/upload", {
        method: "POST",
        headers: { "Accept": "application/json", "X-CSRF-Token": csrfToken() },
        body: body,
      })
        .then(function (response) {
          if (response.ok) return response.json();
          return response.json().catch(function () { return {}; }).then(function (answer) {
            throw new Error(answer.error || "The server had an error. Try again in a moment.");
          });
        }, function () {
          throw new Error("The server does not answer. Try again in a moment.");
        })
        .then(function (media) {
          options.onFileChange([media]);
          return written(textarea, media.url);
        })
        .catch(function (error) {
          // A block passes the reason on to a list of notices that the library
          // never puts on the page, so the author learns it here.
          window.alert(file.name + " was not uploaded. " + error.message);
          if (options.onError) options.onError(error.message);
        })
        .then(function () {
          form.uploads -= 1;
          form.dispatchEvent(new CustomEvent("post:uploaded"));
        });
    });
  }

  // The editor puts the image into the field a moment after it has the answer.
  // Not every block does, so this does not wait for ever.
  function written(textarea, address) {
    var until = Date.now() + 1000;

    return new Promise(function (resolve) {
      (function look() {
        if (textarea.value.includes(address) || Date.now() > until) return resolve();
        setTimeout(look, 20);
      })();
    });
  }

  var SETTINGS = {
    iso: {
      // The block toolbar floats at the block. Docked in the header, the library
      // renders <BlockToolbar hideDragHandle />, which removes the drag grip and
      // the between-blocks inserter that WordPress users expect.
      //
      // No "more" menu: its one entry here would be "Top toolbar", which docks a
      // toolbar with two buttons and leaves the floating one where it is. The
      // library hands the new setting on one level too deep for it to be read.
      moreMenu: false,
      defaultPreferences: { fixedToolbar: false },

      // Popovers rather than docked sidebars. The admin form already owns the
      // right-hand column for post metadata, and two sidebars in one column
      // collide badly.
      sidebar: { inserter: false, inspector: false },
      toolbar: { inserter: true, navigation: false, undo: true, inspector: true },
    },
    editor: {
      hasUploadPermissions: true,
      hasFixedToolbar: false,
      mediaUpload: mediaUpload,
      bodyPlaceholder: "Write your post…",

      // Gutenberg disables the hover "+" between blocks when either of these is
      // on, and they default to undefined rather than false in this bundle.
      isDistractionFree: false,
      hasReducedUI: false,
    },
  };

  // Lets block markup be edited by hand, which is sometimes the quickest way to
  // fix an imported post.
  function wireSourceToggle(textarea) {
    var toggle = document.querySelector("[data-toggle-source]");
    if (!toggle) return;

    toggle.addEventListener("click", function () {
      // attachEditor inserts its own element directly after the textarea.
      var editor = textarea.nextSibling;
      var showingSource = textarea.style.display !== "none";

      textarea.style.display = showingSource ? "none" : "block";
      if (editor && editor.classList && editor.classList.contains("editor")) {
        editor.style.display = showingSource ? "" : "none";
      }
      toggle.textContent = showingSource ? "Edit as source" : "Back to editor";
    });
  }

  function attach() {
    var textarea = document.getElementById("post_content");
    if (!textarea || textarea.dataset.editorAttached === "true") return;

    var placeholder = document.querySelector("[data-editor-placeholder]");
    if (placeholder) placeholder.remove();

    if (!window.wp || typeof window.wp.attachEditor !== "function") {
      console.error("Block editor bundle did not load; leaving the raw textarea in place.");
      textarea.style.display = "block";
      return;
    }

    textarea.dataset.editorAttached = "true";
    window.wp.attachEditor(textarea, SETTINGS);
    wireSourceToggle(textarea);
  }

  document.addEventListener("DOMContentLoaded", attach);
  document.addEventListener("turbo:load", attach);
  // A refused save shows the form again with only turbo:render, no turbo:load.
  // attach does nothing on a textarea it has set up already.
  document.addEventListener("turbo:render", attach);
})();
