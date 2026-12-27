// The featured image in the post editor: the dialog with the library, the
// upload button, and the picture above them, which shows the last choice.
//
// A picked file uploads at once, as an image in the text does. It is an image of
// the library then, and an autosave can keep the choice. Until that is done, the
// file stays in its field. The form sends the field too, and the server lets a
// file win. So the field is emptied when a library image is chosen after it.

(function () {
  "use strict";

  function csrfToken() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.content : "";
  }

  function wire(picker) {
    if (picker.isWired) return;
    picker.isWired = true;

    var form = picker.closest("form");
    var dialog = picker.querySelector("[data-image-dialog]");
    var filter = picker.querySelector("[data-image-filter]");
    var nothing = picker.querySelector("[data-image-nothing]");
    var file = picker.querySelector("[data-image-file]");
    var preview = picker.querySelector("[data-image-preview]");
    var note = picker.querySelector("[data-image-note]");
    var options = Array.from(dialog.querySelectorAll("[data-filename]"));
    var fileUrl;
    var uploading = null; // The picked file, on its way to the library.
    var waiting = null; // The button that was pressed in the meantime.

    function chosen() {
      return dialog.querySelector("input[type=radio]:checked");
    }

    // text says what is chosen when there is no picture of it, or more about it.
    function show(src, text) {
      preview.textContent = "";
      if (src) {
        var image = document.createElement("img");
        image.src = src;
        image.alt = "Chosen featured image";
        preview.append(image);
      } else {
        preview.textContent = "No image";
      }

      say(text);
    }

    function say(text) {
      note.textContent = text || "";
      note.hidden = !text;
    }

    function showLibraryChoice(text) {
      var image = chosen() && chosen().closest("label").querySelector("img");
      show(image && image.src, text);
    }

    picker.querySelector("[data-image-choose]").addEventListener("click", function () {
      dialog.showModal();
      // To the image the post has, and away from the filter, where a phone would
      // open its keyboard over the pictures.
      var current = chosen();
      if (current) current.focus();
    });

    picker.querySelector("[data-image-close]").addEventListener("click", function () {
      dialog.close();
    });

    // A pointer clicks the picture, and the browser then clicks its radio button.
    // The arrow keys click only the radio buttons, each one they pass. So the
    // first closes the dialog and the second goes on. Not on "change": there is
    // none for the image that was chosen already, before a file.
    var byPointer = false;
    dialog.addEventListener("click", function (event) {
      // The dialog has no padding, so this is a click on the dark area round it.
      if (event.target === dialog) return dialog.close();
      if (event.target.type !== "radio") {
        byPointer = Boolean(event.target.closest(".image-option"));
        return;
      }

      file.value = "";
      uploading = null;
      showLibraryChoice();
      if (byPointer) dialog.close();
      byPointer = false;
    });

    dialog.addEventListener("keydown", function (event) {
      if (event.key !== "Enter" || event.target.type === "button") return;
      // It would save the post.
      event.preventDefault();
      if (event.target.type === "radio") dialog.close();
    });

    filter.addEventListener("input", function () {
      var term = filter.value.trim().toLowerCase();
      var matches = options.filter(function (option) {
        option.hidden = !option.dataset.filename.includes(term);
        return !option.hidden;
      });
      nothing.hidden = matches.length > 0 || options.length === 0;
    });

    file.addEventListener("change", function () {
      if (fileUrl) URL.revokeObjectURL(fileUrl);
      fileUrl = null;
      uploading = null;

      var picked = file.files[0];
      if (!picked) return showLibraryChoice();

      fileUrl = URL.createObjectURL(picked);
      show(fileUrl, "Uploading " + picked.name + "…");
      upload(picked);
    });

    function upload(picked) {
      var body = new FormData();
      body.append("file", picked);
      uploading = picked;

      fetch("/admin/media_items/upload", {
        method: "POST",
        headers: { "Accept": "application/json", "X-CSRF-Token": csrfToken() },
        body: body,
      })
        .then(function (response) { return response.json(); })
        .catch(function () { return {}; })
        .then(function (answer) {
          var radio = answer.id && addToLibrary(answer);
          // Another image was chosen in the meantime.
          if (uploading !== picked) return;
          uploading = null;

          if (radio) {
            radio.checked = true;
            file.value = "";
            showLibraryChoice();
          } else if (answer.error && !waiting) {
            file.value = "";
            showLibraryChoice(picked.name + " was not uploaded. " + answer.error);
          } else {
            say(picked.name + " is not uploaded yet. It uploads when you save.");
          }

          // The form still has a file that did not upload. The server says why.
          if (waiting) form.requestSubmit(waiting);
          waiting = null;
        });
    }

    // First after "No image", as the newest.
    function addToLibrary(media) {
      var option = picker.querySelector("[data-image-option]").content.firstElementChild.cloneNode(true);
      option.dataset.filename = media.filename.toLowerCase();
      option.querySelector("img").src = media.url;
      option.querySelector(".image-option__name").textContent = media.filename;
      dialog.querySelector(".image-option").after(option);
      options.unshift(option);

      var radio = option.querySelector("input");
      radio.value = media.id;
      return radio;
    }

    // The form would send the same file a second time. Preview stores nothing.
    form.addEventListener("submit", function (event) {
      var isPreview = event.submitter && event.submitter.dataset.turbo === "false";
      if (!uploading || isPreview) return;

      event.preventDefault();
      waiting = event.submitter;
      say("Uploading " + uploading.name + "… The post is saved after that.");
    });
  }

  function init() {
    document.querySelectorAll("[data-image-picker]").forEach(wire);
  }

  // At once: see post_form.js.
  init();
  document.addEventListener("turbo:load", init);
  // A refused save shows the form again with only this event.
  document.addEventListener("turbo:render", init);
})();
