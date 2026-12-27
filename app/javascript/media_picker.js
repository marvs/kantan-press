// The featured image in the post editor: the dialog with the library, the
// upload button, and the picture above them, which shows the last choice.
//
// The form sends a library image as a radio button and an upload as a file, and
// the server lets the file win. So the file goes when a library image is chosen
// after it.

(function () {
  "use strict";

  function wire(picker) {
    if (picker.isWired) return;
    picker.isWired = true;

    var dialog = picker.querySelector("[data-image-dialog]");
    var filter = picker.querySelector("[data-image-filter]");
    var nothing = picker.querySelector("[data-image-nothing]");
    var file = picker.querySelector("[data-image-file]");
    var preview = picker.querySelector("[data-image-preview]");
    var note = picker.querySelector("[data-image-note]");
    var options = Array.from(dialog.querySelectorAll("[data-filename]"));
    var fileUrl;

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

      note.textContent = text || "";
      note.hidden = !text;
    }

    function showLibraryChoice() {
      var image = chosen() && chosen().closest("label").querySelector("img");
      show(image && image.src);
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

      var picked = file.files[0];
      if (!picked) return showLibraryChoice();

      fileUrl = URL.createObjectURL(picked);
      show(fileUrl, picked.name + ", uploads when you save");
    });
  }

  function init() {
    document.querySelectorAll("[data-image-picker]").forEach(wire);
  }

  document.addEventListener("DOMContentLoaded", init);
  document.addEventListener("turbo:load", init);
  // A refused save shows the form again with only this event.
  document.addEventListener("turbo:render", init);
})();
