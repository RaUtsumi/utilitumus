(() => {
  const panel = document.querySelector(".find"),
    field = panel.querySelector("input"),
    reset = panel.querySelector("button");
  const groups = [...document.querySelectorAll(".group")],
    cards = [...document.querySelectorAll(".cards a")];
  const normalize = (s) => s.toLowerCase().replaceAll("ё", "е");
  function filter() {
    const terms = normalize(field.value.trim()).split(/\s+/);
    let n = 0;
    for (const a of cards) {
      const haystack = normalize(a.textContent + " " + a.getAttribute("href").split("/")[0] + " " + (a.dataset.alias || ""));
      a.hidden = !terms.every((term) => haystack.includes(term));
      if (!a.hidden) n++;
    }
    groups.forEach((g) => (g.hidden = !g.querySelector(".cards a:not([hidden])")));
    reset.hidden = !field.value;
    panel.querySelector("output").textContent = n + " / " + cards.length;
    document.querySelector(".empty").hidden = !!n;
  }
  function clearFilter() {
    field.value = "";
    filter();
  }
  field.oninput = filter;
  reset.onclick = () => {
    clearFilter();
    field.focus();
  };
  field.addEventListener("keydown", (event) => {
    if (event.isComposing) return;
    if (event.key === "Escape") {
      event.preventDefault();
      clearFilter();
    } else if (event.key === "Enter") {
      const matches = cards.filter((card) => !card.hidden);
      if (matches.length === 1) matches[0].click();
    }
  });
  document.querySelectorAll('nav a[href*="#"]').forEach((a) => a.addEventListener("click", clearFilter));
  window.addEventListener("pageshow", filter);
  panel.hidden = false;
  filter();
})();
