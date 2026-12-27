// The settings page of a theme: the preview follows the form before a save.
// Without this script the tabs still work, and show the saved settings.

(function () {
  "use strict";

  // A drag in the colour picker sends a change for every step.
  var PAUSE = 150;
  // A slow image must not keep the old page on the screen for ever.
  var LONGEST_WAIT = 3000;

  function changed(field) {
    if (field.type === "radio" || field.type === "checkbox") return field.checked !== field.defaultChecked;
    if (field.options) return Array.from(field.options).some(function (option) { return option.selected !== option.defaultSelected; });
    return field.name.indexOf("settings[") === 0 && field.value !== field.defaultValue;
  }

  function wire(form, preview) {
    var screen = preview.querySelector(".preview__screen");
    // Turbo's copy of the page can have one that was still on its way.
    screen.querySelectorAll(".is-loading").forEach(function (left) { left.remove(); });

    var frame = screen.querySelector("iframe");
    var tabs = Array.from(preview.querySelectorAll("[data-view]"));
    var openTab = tabs.find(function (tab) { return tab.hasAttribute("aria-current"); });
    // Not from the frame: in Turbo's copy, that address has old values in it.
    var address = openTab ? openTab.href : new URL(preview.dataset.themePreview, location.href).href;
    var next = null;
    var timer = null;

    // The page in the open tab, with the values in the form.
    function wanted() {
      var url = new URL(address);
      new FormData(form).forEach(function (value, name) {
        if (name.indexOf("settings[") === 0) url.searchParams.append(name, value);
      });
      return url.href;
    }

    // The new page loads behind the old one and then takes its place, so the
    // preview does not go white at every step of a drag through the colours.
    function show(keepPlace) {
      if (next) next.remove();

      var loading = next = frame.cloneNode();
      loading.className = "is-loading";
      loading.src = wanted();

      function takeOver() {
        if (next !== loading) return;

        if (keepPlace) loading.contentWindow.scrollTo(0, frame.contentWindow.scrollY);
        loading.className = "";
        frame.remove();
        frame = loading;
        next = null;
        screen.removeAttribute("aria-busy");
      }

      loading.addEventListener("load", takeOver);
      setTimeout(takeOver, LONGEST_WAIT);
      screen.setAttribute("aria-busy", "true");
      screen.append(loading);
    }

    function open(tab) {
      tabs.forEach(function (other) {
        if (other === tab) other.setAttribute("aria-current", "true");
        else other.removeAttribute("aria-current");
      });
      address = tab.href;
    }

    tabs.forEach(function (tab) {
      tab.addEventListener("click", function (event) {
        // With a key held down, the link opens a tab of the browser.
        if (event.metaKey || event.ctrlKey || event.shiftKey) return;

        event.preventDefault();
        open(tab);
        show(false);
      });
    });

    if (!form) return;

    function markSwatches(picker) {
      picker.parentElement.querySelectorAll(".swatch").forEach(function (swatch) {
        swatch.setAttribute("aria-pressed", String(swatch.value === picker.value));
      });
    }

    form.addEventListener("click", function (event) {
      var swatch = event.target.closest(".swatch");
      if (!swatch) return;

      var picker = swatch.parentElement.querySelector("input[type=color]");
      picker.value = swatch.value;
      picker.dispatchEvent(new Event("input", { bubbles: true }));
    });

    form.addEventListener("input", function (event) {
      if (event.target.type === "color") markSwatches(event.target);

      // The cover's height shows on a post only: open that tab.
      var field = event.target.closest("[data-preview-view]");
      var tab = field && tabs.find(function (each) { return each.dataset.view === field.dataset.previewView; });
      var moves = tab && !tab.hasAttribute("aria-current");
      if (moves) open(tab);

      clearTimeout(timer);
      timer = setTimeout(function () { show(!moves); }, event.target.type === "color" ? PAUSE : 0);
    });

    // The browser can put unsaved values back into the form: after a reload, or
    // on the way back to this page.
    if (Array.from(form.elements).some(changed)) {
      form.querySelectorAll("input[type=color]").forEach(markSwatches);
      show(false);
    }
  }

  function setUp() {
    var preview = document.querySelector("[data-theme-preview]");
    // A property, and not an attribute: Turbo's copy of the page for the Back
    // button keeps attributes and loses the listeners.
    if (!preview || preview.isWired) return;

    preview.isWired = true;
    wire(document.querySelector("[data-theme-settings]"), preview);
  }

  // Turbo can add this file to a page that is already there.
  if (document.readyState !== "loading") setUp();
  document.addEventListener("DOMContentLoaded", setUp);
  document.addEventListener("turbo:load", setUp);
  document.addEventListener("turbo:render", setUp);
})();
