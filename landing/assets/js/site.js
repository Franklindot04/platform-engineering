// Landing page behaviour: theme toggle, Menu button below 960 px, sidebar current link
// and the Copy button. The theme itself is set before the first paint by the small
// script in the page head.
(function () {
  "use strict";

  var root = document.documentElement;
  var STORAGE_KEY = "theme";

  // Theme

  function storedTheme() {
    try {
      var value = localStorage.getItem(STORAGE_KEY);
      return value === "light" || value === "dark" ? value : null;
    } catch (e) {
      return null;
    }
  }

  function applyTheme(theme) {
    root.setAttribute("data-theme", theme);
    var label = theme === "dark" ? "Switch to light theme" : "Switch to dark theme";
    var toggles = document.querySelectorAll("[data-theme-toggle]");
    for (var i = 0; i < toggles.length; i++) {
      toggles[i].setAttribute("aria-label", label);
      toggles[i].setAttribute("title", label);
    }
  }

  var systemDark = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;

  applyTheme(root.getAttribute("data-theme") === "dark" ? "dark" : "light");

  // Follow the system setting until the visitor picks a theme.
  if (systemDark) {
    var onSystemChange = function (event) {
      if (!storedTheme()) applyTheme(event.matches ? "dark" : "light");
    };
    if (systemDark.addEventListener) systemDark.addEventListener("change", onSystemChange);
    else if (systemDark.addListener) systemDark.addListener(onSystemChange);
  }

  document.addEventListener("click", function (event) {
    var toggle = event.target.closest("[data-theme-toggle]");
    if (!toggle) return;
    var next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
    applyTheme(next);
    try {
      localStorage.setItem(STORAGE_KEY, next);
    } catch (e) {
      // Storage can be unavailable; the pick then lasts for this page view only.
    }
  });

  // Menu button below 960 px

  var side = document.getElementById("side");
  var menuButton = document.querySelector("[data-menu-toggle]");
  var narrowQuery = window.matchMedia ? window.matchMedia("(max-width: 959.98px)") : null;

  function setMenu(open) {
    if (!side || !menuButton) return;
    side.classList.toggle("is-open", open);
    menuButton.setAttribute("aria-expanded", open ? "true" : "false");
    menuButton.textContent = open ? "Close menu" : "Menu";
  }

  if (menuButton) {
    menuButton.addEventListener("click", function () {
      setMenu(menuButton.getAttribute("aria-expanded") !== "true");
    });
  }

  // Esc closes the menu and puts focus back on the Menu button.
  document.addEventListener("keydown", function (event) {
    if (event.key !== "Escape" && event.key !== "Esc") return;
    if (!menuButton || menuButton.getAttribute("aria-expanded") !== "true") return;
    setMenu(false);
    menuButton.focus();
  });

  // Crossing the 960 px line closes the menu.
  if (narrowQuery) {
    var onWidthChange = function () {
      setMenu(false);
    };
    if (narrowQuery.addEventListener) narrowQuery.addEventListener("change", onWidthChange);
    else if (narrowQuery.addListener) narrowQuery.addListener(onWidthChange);
  }

  // Sidebar: a click on a link closes the menu. A link to a part of this page also
  // becomes the current one; the Docs and GitHub entries at the top leave the page.

  if (side) {
    side.addEventListener("click", function (event) {
      var link = event.target.closest(".side-link");
      if (!link) return;
      if (link.closest("[data-menu-site]")) {
        setMenu(false);
        return;
      }
      var links = side.querySelectorAll(".side-link");
      for (var i = 0; i < links.length; i++) {
        links[i].setAttribute("aria-current", links[i] === link ? "page" : "false");
      }
      setMenu(false);
    });
  }

  // Copy button

  var copyButton = document.querySelector("[data-copy]");
  if (copyButton) {
    var copyLabel = copyButton.querySelector("[aria-live]") || copyButton;
    var copyTimer = null;
    var commands = Array.prototype.map
      .call(document.querySelectorAll("[data-cmd]"), function (el) {
        return el.textContent;
      })
      .join("\n") + "\n";

    var copyWithTextarea = function () {
      var area = document.createElement("textarea");
      area.value = commands;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.opacity = "0";
      document.body.appendChild(area);
      area.select();
      var ok = false;
      try {
        ok = document.execCommand("copy");
      } catch (e) {
        ok = false;
      }
      document.body.removeChild(area);
      return ok;
    };

    var showResult = function (ok) {
      copyLabel.textContent = ok ? "Copied" : "Copy failed";
      clearTimeout(copyTimer);
      copyTimer = setTimeout(function () {
        copyLabel.textContent = "Copy";
      }, 2000);
    };

    copyButton.addEventListener("click", function () {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(commands).then(
          function () {
            showResult(true);
          },
          function () {
            showResult(copyWithTextarea());
          }
        );
      } else {
        showResult(copyWithTextarea());
      }
    });
  }
})();
