// The post editor around the block editor: the settings panel and the title.
// Without it the form still works. The panel then stays as the server drew it.

(function () {
  "use strict";

  // The width at which admin.css puts the panel beside the text, not over it.
  var beside = window.matchMedia("(min-width: 1100px)");

  // Read by the server, so the next page already comes with the panel open or
  // shut and the text does not move.
  function remember(open) {
    document.cookie = "post_settings=" + (open ? "open" : "closed") + "; path=/admin; max-age=31536000; samesite=lax";
  }

  function wirePanel(form) {
    var panel = form.querySelector("[data-post-settings]");
    var toggle = form.querySelector("[data-settings-toggle]");

    function isOpen() {
      return getComputedStyle(panel).display !== "none";
    }

    function tell() {
      toggle.setAttribute("aria-expanded", String(isOpen()));
    }

    // Two states, one for each layout: a panel opened over the text on a tablet
    // is not a wish to have it open, nor the other way round.
    function set(open) {
      if (beside.matches) form.classList.toggle("is-settings-closed", !open);
      else form.classList.toggle("is-settings-over", open);
      tell();
    }

    toggle.addEventListener("click", function () {
      var open = !isOpen();
      set(open);

      if (beside.matches) {
        remember(open);
      } else if (open) {
        // The panel is as tall as the screen under the bar. At the top of the
        // page its foot would be below the screen.
        panel.scrollIntoView({ block: "nearest" });
        panel.focus({ preventScroll: true });
      }
    });

    form.addEventListener("keydown", function (event) {
      var over = !beside.matches && isOpen();
      if (event.key !== "Escape" || !over || event.target.closest("dialog")) return;

      set(false);
      toggle.focus();
    });

    // The browser cannot point at a wrong date in a closed panel, and then it
    // refuses the save without a word.
    form.addEventListener("invalid", function (event) {
      if (panel.contains(event.target) && !isOpen()) set(true);
    }, true);

    beside.addEventListener("change", tell);
    tell();
  }

  // A title can be longer than the line, so the field is a textarea that grows.
  // It still behaves as a one-line field: Enter saves, and it takes no breaks.
  function wireTitle(form) {
    var title = form.querySelector("#post_title");
    var growsItself = window.CSS && CSS.supports("field-sizing", "content");
    var width;

    function fit() {
      if (growsItself) return;
      title.style.height = "auto";
      title.style.height = title.scrollHeight + "px";
    }

    title.addEventListener("keydown", function (event) {
      if (event.key !== "Enter" || event.isComposing) return;
      event.preventDefault();
      form.requestSubmit(form.querySelector("[data-save]"));
    });

    title.addEventListener("input", function () {
      if (/[\r\n]/.test(title.value)) {
        var before = oneLine(title.value.slice(0, title.selectionEnd));
        title.value = oneLine(title.value);
        title.setSelectionRange(before.length, before.length);
      }
      fit();
    });

    // The width changes with the window and the panel, and the lines with it.
    if (!growsItself) {
      new ResizeObserver(function () {
        if (title.offsetWidth === width) return;
        width = title.offsetWidth;
        fit();
      }).observe(title);
      document.fonts.ready.then(fit);
    }
  }

  function oneLine(text) {
    return text.replace(/\s*[\r\n]+\s*/g, " ");
  }

  function wire() {
    document.querySelectorAll("[data-post-form]").forEach(function (form) {
      if (form.isWired) return;
      form.isWired = true;

      wirePanel(form);
      wireTitle(form);
    });
  }

  // At once, because the script is deferred and the page is there. The event
  // DOMContentLoaded comes only after the large bundle of the block editor.
  wire();
  document.addEventListener("turbo:load", wire);
  // A refused save shows the form again with only this event.
  document.addEventListener("turbo:render", wire);
})();
