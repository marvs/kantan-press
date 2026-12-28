// Keeps what the author types in the post editor, so that a closed tab, a wrong
// click or a save that fails takes nothing away. A moment after each change it
// goes to the server as an autosave: see Posts::Autosave. The post itself changes
// only when the author saves it.

(function () {
  "use strict";

  var QUIET = 2000; // An autosave goes out this long after the last change,
  var LONGEST = 15000; // or this long after the first, while the author types on.
  var AGAIN = 15000; // After one that failed, this long until the next try.
  var PATIENCE = 3000; // A save, or a link, waits no longer than this for it.

  // A browser finishes a request after the page has closed, up to 64 KB of it.
  var SMALL = 60000;

  // The name of this page, new each time it loads. The same post can be open in
  // another tab or on another device, and the older page must not write over what
  // the newer one sent. See PostAutosave.known_to.
  var PAGE_TOKEN = Date.now().toString(36) + Math.random().toString(36).slice(2);

  var SIGN_IN = "/session/new";
  var ON_ITS_WAY = "autosave_on_its_way";

  function csrfToken() {
    var meta = document.querySelector('meta[name="csrf-token"]');
    return meta ? meta.content : "";
  }

  // What the form sends for each field of the post. Not a picked file, which
  // media_picker.js uploads.
  function read(form) {
    var fields = {};
    new FormData(form).forEach(function (value, name) {
      var field = /^post\[(\w+)\]/.exec(name);
      if (!field || typeof value !== "string") return;
      (fields[field[1]] = fields[field[1]] || []).push([name, value]);
    });
    return fields;
  }

  // The same, as the server made the page, whatever was typed before this ran.
  function readOriginal(form) {
    var copy = form.cloneNode(true);
    copy.reset();
    return read(copy);
  }

  // The block editor makes an empty paragraph of no text.
  function essence(entries) {
    return JSON.stringify((entries || []).map(function (entry) {
      return entry[1].replace(/<!-- wp:paragraph -->\s*<p><\/p>\s*<!-- \/wp:paragraph -->\s*/g, "").trim();
    }));
  }

  // Answers what the promise does, or false after PATIENCE.
  function within(promise) {
    return Promise.race([promise, new Promise(function (resolve) { setTimeout(resolve, PATIENCE, false); })]);
  }

  function wire(form) {
    if (form.isKept) return;
    form.isKept = true;

    var text = form.querySelector("[data-post-text]");
    var picture = form.querySelector("[data-image-file]");
    var note = form.querySelector("[data-autosave-note]");
    var alert = form.querySelector("[data-autosave-alert]");
    var strip = form.querySelector("[data-unsaved]");
    var address = form.dataset.autosaveAddress;

    // After a refused save, the server keeps what was typed, but not over newer
    // text from another page. Then nothing on this one is kept.
    var isUnkept = "autosaveUnkept" in form.dataset;
    var original = isUnkept ? {} : readOriginal(form);
    var isInText = isUnkept;
    // What the page opened with from an earlier autosave. The server puts each
    // autosave in the place of the last one, so these go along every time.
    var early = JSON.parse(form.dataset.autosaveKept);

    var known = null; // What the server has, once this page has sent something.
    var sending = null; // The autosave on its way.
    var failure = null; // The last one, when it failed.
    var waiting = null; // The save button, pressed while an image was uploading.
    var submitted = null; // The form of this page that is on its way.
    var isKeptBack = false; // Its answer would have taken the editor away.
    var isGivenUp = false; // The author agreed to lose the last changes.

    var seen = null, changedAt, waitsSince;
    var life = new AbortController();
    var timer = setInterval(tick, 1000);

    document.querySelectorAll("[name=page_token]").forEach(function (field) { field.value = PAGE_TOKEN; });

    function listen(target, type, handler, isCapture) {
      target.addEventListener(type, handler, { signal: life.signal, capture: Boolean(isCapture) });
    }

    // --- What to send ---------------------------------------------------------

    // As soon as it has loaded, the block editor writes the text in its own way
    // into the field. Nobody typed that, and there is no event for it. So the
    // text starts as it stands when the author first goes into it.
    ["keydown", "pointerdown", "input", "paste", "drop"].forEach(function (type) {
      listen(text, type, function (event) {
        var isSource = event.target.id === "post_content";
        if (isInText || event.target.id === "post_title" || !(isSource || text.querySelector("[data-block]"))) return;

        isInText = true;
        original.content = read(form).content;
      }, true);
    });

    // All that the server should have, or null while the page is as it came.
    function current() {
      var now = read(form);
      var changed = Object.keys(now).filter(function (name) {
        return (name !== "content" || isInText) && essence(now[name]) !== essence(original[name]);
      });
      if (known === null && !changed.length) return null;

      return JSON.stringify(Object.keys(now).filter(function (name) {
        return changed.includes(name) || early.includes(name);
      }).flatMap(function (name) { return now[name]; }));
    }

    function isUnsent() {
      var latest = current();
      return latest !== null && latest !== (sending ? sending.text : known);
    }

    // --- Sending it -----------------------------------------------------------

    function send() {
      var request = { text: current(), abort: new AbortController() };
      var entries = JSON.parse(request.text);
      var body = new FormData();
      entries.forEach(function (entry) { body.append(entry[0], entry[1]); });

      request.size = new Blob([request.text]).size;
      request.outlivesPage = request.size + (sending ? sending.size : 0) < SMALL;
      if (sending) sending.abort.abort();
      sending = request;

      // Loaded anew, the page then finds the text again.
      if (address) history.replaceState(history.state, "", address);
      address = null;

      request.done = fetch(form.dataset.autosaveUrl + "&page_token=" + PAGE_TOKEN, {
        // Nothing is left when the author has taken everything back.
        method: entries.length ? "PUT" : "DELETE",
        headers: { "Accept": "application/json", "X-CSRF-Token": csrfToken() },
        body: entries.length ? body : null,
        keepalive: request.outlivesPage,
        signal: request.abort.signal,
      }).then(function (response) {
        if (!response.ok) return failed(request, response.status);
        if (response.status === 204) return worked(request, false);
        return response.json().then(function (answer) { return worked(request, answer.kept); });
      }).catch(function () { return failed(request, 0); });
    }

    // Both answer if the server has the text. A request that a newer one has
    // replaced does not count any more.
    function worked(request, isKept) {
      if (sending !== request) return true;
      sending = null;
      known = request.text;
      waitsSince = null;
      forgive();
      show(isKept);
      return true;
    }

    function failed(request, status) {
      if (sending !== request) return true;
      sending = null;
      failure = { status: status, at: Date.now() };
      explain("Autosave failed", status, "This page tries again every 15 seconds. Keep it open.");
      return false;
    }

    function forgive() {
      if (failure) tell([]);
      failure = null;
    }

    function tick() {
      if (!form.isConnected) return stop();

      var now = Date.now();
      var latest = current();
      if (latest !== seen) {
        seen = latest;
        changedAt = now;
        isGivenUp = false;
      }

      if (submitted || sending) return;
      if (!isUnsent()) {
        waitsSince = null;
        return forgive();
      }

      waitsSince = waitsSince || now;
      if (failure ? now - failure.at >= AGAIN : now - changedAt >= QUIET || now - waitsSince >= LONGEST) send();
    }

    // Turbo has put another page in the place of this one.
    function stop() {
      if (!submitted && isUnsent()) send();
      clearInterval(timer);
      life.abort();
    }

    // --- Telling the author ---------------------------------------------------

    function show(isKept) {
      var age = strip && strip.querySelector("[data-autosave-age]");
      if (age) age.remove();
      if (strip && !isKept) strip.remove();
      if (waiting) return;

      var time = new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
      note.textContent = isKept ? "Autosaved " + time : "";

      // Beside "Published" a phone has no room for the time.
      if (isKept && form.dataset.autosaveLive) {
        var when = document.createElement("span");
        when.className = "editor-bar__time";
        when.textContent = " " + time;
        note.replaceChildren("Autosaved", when, ", not live yet");
      }
    }

    // Only when it says something else: a screen reader reads each change.
    function tell(parts) {
      var said = document.createElement("p");
      said.append.apply(said, parts);
      if (said.textContent !== alert.textContent) alert.replaceChildren.apply(alert, parts);
    }

    function explain(what, status, later) {
      if (status === 401) {
        var link = document.createElement("a");
        link.href = SIGN_IN;
        link.target = "_blank";
        link.textContent = "Sign in again in another tab";
        tell([what + ": you are signed out. ", link, ", then come back here."]);
      } else if (status === 409) {
        tell([what + ": there are newer unsaved changes, from another tab or device. Copy your last changes, then reload this page."]);
      } else if (!status) {
        tell([what + ": the server does not answer. " + later]);
      } else if (status >= 500) {
        tell([what + ": the server had an error. " + later]);
      } else {
        tell([what + ": the server refused it. Copy your last changes, then reload this page."]);
      }
    }

    // --- Before something takes the page away ---------------------------------

    // The featured image, or one in the text. No autosave has it until then.
    function isUploading() {
      return picture.files.length > 0 || form.uploads > 0;
    }

    // Answers if the server has everything.
    function flush() {
      if (!sending && isUnsent()) send();
      if (sending) return sending.done.then(function (isDone) { return isDone && flush(); });
      return Promise.resolve(!isUploading());
    }

    function leave(go) {
      within(flush()).then(function (isDone) {
        if (!isDone && !window.confirm("Your last changes are not autosaved. Leave and lose them?")) return;
        isGivenUp = !isDone;
        go();
      });
    }

    listen(document, "turbo:before-visit", function (event) {
      if (submitted || isGivenUp || !(sending || isUnsent() || isUploading())) return;
      event.preventDefault();
      leave(function () { window.Turbo.visit(event.detail.url); });
    });

    // The browser asks for the next page at the same moment. If that is this page
    // again, see the end of this file.
    function sendLast() {
      if (submitted || isGivenUp) return;
      if (isUnsent()) send();
      if (sending) sessionStorage.setItem(ON_ITS_WAY, Date.now());
    }
    listen(window, "pagehide", sendLast);

    listen(window, "beforeunload", function (event) {
      sendLast();
      if (submitted || isGivenUp) return;
      if (isUploading() || failure || (sending && !sending.outlivesPage)) event.preventDefault();
    });

    // On a phone, a tab in the background can be gone without another event.
    // And who comes back from signing in should not have to wait.
    function catchUp() {
      if (!submitted && (document.hidden || failure) && isUnsent()) send();
    }
    listen(document, "visibilitychange", catchUp);
    listen(window, "online", catchUp);

    // --- The forms of the page ------------------------------------------------

    // The text has only an empty place for an image that is on its way: see
    // mediaUpload in block_editor.js. A save now would lose the image, so it waits.
    // Preview stores nothing. media_picker.js does the same for the featured image.
    listen(form, "submit", function (event) {
      var isPreview = event.submitter && event.submitter.dataset.turbo === "false";
      if (!form.uploads || isPreview) return;

      event.preventDefault();
      waiting = event.submitter;
      note.textContent = "Saving after the upload…";
    });

    listen(form, "post:uploaded", function () {
      if (form.uploads || !waiting) return;

      var pressed = waiting;
      waiting = null;
      note.textContent = "";
      form.requestSubmit(pressed);
    });

    // The page that comes next does not have what is typed from here on.
    function hold(sent) {
      submitted = sent;
      submitted.focused = document.activeElement;
      form.inert = true;
    }

    function release() {
      if (!submitted) return;
      form.inert = false;
      if (form.contains(submitted.focused)) submitted.focused.focus({ preventScroll: true });
      submitted = null;
    }

    listen(document, "turbo:before-fetch-request", function (event) {
      var sent = event.target;
      if (!(sent instanceof HTMLFormElement)) return;
      event.preventDefault();

      // "Sign out" takes the page away as a link does.
      if (sent !== form && !sent.matches("#delete-post, #discard-autosave")) return leave(event.detail.resume);

      hold(sent);
      // Before a save, the server gets the text in any case. Before a discard, no
      // autosave may still be on its way: it would bring the text back.
      within(sent === form ? flush() : Promise.resolve(sending && sending.done)).then(function () {
        if (sent !== form || !failure || failure.status !== 401) return event.detail.resume();

        // The answer would be the sign-in page, in the place of the editor.
        release();
        explain("The post was not saved", 401);
      });
    });

    listen(form, "turbo:before-fetch-response", function (event) {
      var answer = event.detail.fetchResponse;
      var status = answer.location.pathname === SIGN_IN ? 401 : answer.statusCode;
      // The form again, with what to correct. After an autosave with the same
      // answer it is an error page.
      var isForm = status === 422 && !(failure && failure.status === 422);
      if (status < 400 || isForm) return;

      event.preventDefault();
      isKeptBack = true;
      explain("The post was not saved", status, "Keep this page open and save again in a moment.");
    });

    listen(form, "turbo:fetch-request-error", function () {
      explain("The post was not saved", 0, "Keep this page open and save again in a moment.");
    });

    // Turbo has given the button back by now, so it can have its focus again.
    listen(document, "turbo:submit-end", function (event) {
      if (isKeptBack || !event.detail.success) release();
      isKeptBack = false;
    });
  }

  function wireAll() {
    document.querySelectorAll("[data-post-form]").forEach(wire);
  }

  // The page before this one sent its text as it closed, and the server may have
  // made this page first, without the last words. One more load has them.
  var sentAt = Number(sessionStorage.getItem(ON_ITS_WAY));
  sessionStorage.removeItem(ON_ITS_WAY);

  if (Date.now() - sentAt < 60000) {
    location.reload();
  } else {
    // At once: see post_form.js.
    wireAll();
    document.addEventListener("turbo:load", wireAll);
    // A refused save shows the form again with only this event.
    document.addEventListener("turbo:render", wireAll);
  }
})();
