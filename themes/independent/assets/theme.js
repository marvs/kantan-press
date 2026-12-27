// The two things this theme cannot do in markup: fade the title out as a cover
// image scrolls away, and list a post's headings beside it.
//
// Plain browser JavaScript on purpose: Kantan Press has no build step, and a
// theme must not depend on the app's importmap.
(function () {
  "use strict";

  fadeTitle();
  listSections();

  function fadeTitle() {
    var cover = document.querySelector(".post-cover");
    var meta = cover && cover.querySelector(".cover-meta");
    if (!meta) return;

    // Someone who has asked for less motion gets a title that simply stays put.
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    var ticking = false;

    // From the cover's own top edge: the bar above it scrolls away first, and
    // the title stays whole until it has.
    function update() {
      ticking = false;

      var box = cover.getBoundingClientRect();
      if (!box.height) return;

      meta.style.opacity = String(Math.min(1, Math.max(0, 1 + box.top / box.height)));
    }

    function schedule() {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(update);
    }

    window.addEventListener("scroll", schedule, { passive: true });
    window.addEventListener("resize", schedule);
    update();
  }

  // Fills the "Sections" list, which post.liquid prints empty and hidden.
  function listSections() {
    var toc = document.querySelector(".toc");
    if (!toc) return;

    var headings = sectionHeadings(document.querySelector(".entry-content"));

    // The template counts tags and this counts words, so a blank heading can
    // leave one entry or none. Give the place back.
    if (headings.length < 2) {
      toc.remove();
      document.querySelector(".post--sections").classList.remove("post--sections");
      return;
    }

    var list = toc.querySelector("ol");
    var comments = list.firstElementChild; // or null, and then each entry goes last
    var target = null;

    headings.forEach(function (heading) {
      var link = document.createElement("a");
      link.href = "#" + encodeURIComponent(headingId(heading));
      link.textContent = heading.textContent.trim();
      if (link.hash === window.location.hash) target = heading;

      var item = document.createElement("li");
      item.appendChild(link);
      list.insertBefore(item, comments);
    });

    // Open beside the text on a wide screen, where the summary is a heading and
    // not a switch. Folded above it on a narrow one. The width is theme.css's.
    var wide = window.matchMedia("(min-width: 860px)");
    function fit() {
      toc.querySelector("details").open = wide.matches;
      toc.querySelector("summary").tabIndex = wide.matches ? -1 : 0;
    }
    wide.addEventListener("change", fit);
    fit();
    toc.hidden = false;

    // The browser looked for the address's #heading before it had an id. Only for
    // a reader who arrives: on a reload, or on the way back from another page,
    // the browser returns to the place the reader left.
    var visit = performance.getEntriesByType("navigation")[0];
    if (target && (!visit || visit.type === "navigate")) target.scrollIntoView();
  }

  // The first level the post uses at least twice. Imported posts start at h2,
  // h3 or h4, so no one level fits them all.
  function sectionHeadings(content) {
    var found = [];
    ["h2", "h3", "h4", "h5", "h6"].some(function (level) {
      found = Array.from(content.querySelectorAll(level)).filter(function (heading) {
        return heading.textContent.trim() !== "";
      });
      return found.length > 1;
    });
    return found;
  }

  // The app serves stored markup as the author wrote it, so headings get their
  // ids here. An id that is there already stays, because a link may point at it,
  // unless an earlier element has the same one: a link never reaches the second.
  function headingId(heading) {
    if (heading.id && document.getElementById(heading.id) === heading) return heading.id;

    var words = heading.textContent.trim().toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "-").replace(/^-|-$/g, "") || "section";
    var id = words;
    for (var n = 2; document.getElementById(id); n++) id = words + "-" + n;

    heading.id = id;
    return id;
  }
})();
