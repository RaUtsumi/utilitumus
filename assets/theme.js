(() => {
  const root = document.documentElement;
  root.dataset.theme = "dark";
  try {
    const saved = localStorage.getItem("utilitumus.theme");
    if (["light", "dark"].includes(saved)) root.dataset.theme = saved;
  } catch {} // Local file previews may disable storage.
  document.addEventListener("DOMContentLoaded", () => {
    const button = document.createElement("button");
    button.className = "theme";
    const dark = () => root.dataset.theme === "dark";
    function update() {
      const ru = root.lang === "ru";
      button.textContent = dark() ? "☼" : "☾";
      button.title = dark() ? (ru ? "Светлая тема" : "Light theme") : (ru ? "Тёмная тема" : "Dark theme");
      button.setAttribute("aria-label", button.title);
    }
    button.onclick = () => {
      root.dataset.theme = dark() ? "light" : "dark";
      try { localStorage.setItem("utilitumus.theme", root.dataset.theme); } catch {}
      update();
    };
    document.querySelector("header").append(button);
    update();
  });
})();
