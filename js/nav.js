/**
 * Primary navigation menus shared by every page.
 *
 * The header groups its links under a few buttons (Learn, Modules, Extend).
 * On wide screens each button opens a small drop-down; on phones the menu
 * is already collapsed behind "Menu", so the groups are shown expanded and
 * this script only marks the current page.
 *
 * Without JavaScript the drop-downs still open on hover and keyboard focus
 * (see site.css), so this file only adds click/tap support, closing on an
 * outside click or Escape, and the current-page highlight.
 */
(function () {
  "use strict";

  var nav = document.querySelector(".site-nav");
  if (!nav) return;
  // Hands keyboard opening over to the buttons (site.css opens menus on
  // focus only while this class is absent, i.e. without JavaScript).
  nav.classList.add("has-js");
  var toggles = Array.prototype.slice.call(
    nav.querySelectorAll(".nav-group-toggle")
  );

  /** Closes every drop-down except [keep], if given. */
  function closeAll(keep) {
    toggles.forEach(function (toggle) {
      if (toggle !== keep) toggle.setAttribute("aria-expanded", "false");
    });
  }

  // A tap or click on a group button opens its menu and closes the others.
  toggles.forEach(function (toggle) {
    toggle.addEventListener("click", function (event) {
      event.stopPropagation();
      var open = toggle.getAttribute("aria-expanded") === "true";
      closeAll(toggle);
      toggle.setAttribute("aria-expanded", open ? "false" : "true");
    });
  });

  // Clicking anywhere else, or pressing Escape, closes the open menu.
  document.addEventListener("click", function (event) {
    if (!nav.contains(event.target)) closeAll();
  });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape") closeAll();
  });

  // Highlight the link to the page being read, and the group holding it,
  // so the visitor knows where they are once the menus are folded.
  var here = location.pathname.replace(/index\.html$/, "");
  nav.querySelectorAll(".nav-menu a, .site-nav > a").forEach(function (link) {
    var target = new URL(link.getAttribute("href"), location.href).pathname;
    if (target.replace(/index\.html$/, "") !== here) return;
    link.setAttribute("aria-current", "page");
    var group = link.closest(".nav-group");
    if (group) group.classList.add("is-current");
  });
})();
