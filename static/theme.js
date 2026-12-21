// Light/dark toggle. The initial theme is set before first paint by the
// inline script in each page's <head>; this file wires up the button and
// remembers the choice in localStorage.
(function () {
  var root = document.documentElement;
  var button = document.querySelector("[data-theme-toggle]");
  if (!button) {
    return;
  }

  function isDark() {
    return root.getAttribute("data-theme") === "dark";
  }

  function render() {
    button.setAttribute("aria-pressed", String(isDark()));
  }

  button.addEventListener("click", function () {
    var next = isDark() ? "light" : "dark";
    root.setAttribute("data-theme", next);
    try {
      localStorage.setItem("theme", next);
    } catch (error) {
      // Storage can be unavailable (private mode); the toggle still works.
    }
    render();
  });

  button.hidden = false;
  render();
})();
