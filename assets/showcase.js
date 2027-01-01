(() => {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const grid = document.querySelector('.showroom video');
  const dialog = document.querySelector('#tour');
  const full = dialog.querySelector('video');
  const buttons = [...document.querySelectorAll('[data-scene]')];
  const clips = [...document.querySelectorAll('.screen video')];
  const stage = document.querySelector('#stage');
  const guide = document.querySelector('#guide');
  const locale = document.documentElement.lang === 'ru' ? 'ru/' : './';
  let active = 'pin';
  const play = video => video.play().catch(() => {}); // Keep the poster if playback is blocked.
  function pause() { clips.forEach(v => v.pause()); }
  function show(scene, start = true) {
    pause();
    for (const clip of clips) clip.hidden = clip.id !== 'clip-' + scene;
    const current = clips.find(v => !v.hidden);
    current.currentTime = 0;
    if (start) play(current);
  }
  function select(scene, start) {
    active = scene;
    for (const b of buttons) b.setAttribute('aria-pressed', b.dataset.scene === active);
    guide.href = locale + ({layout: 'windows/index.html', request: 'faq.html#ai-modules'}[scene] || 'fans/index.html');
    show(scene, start);
  }
  buttons.forEach(b => b.onclick = () => select(b.dataset.scene, true));
  document.querySelector('#clip-request').onended = () => {
    if (active === 'request') show('approve');
  };
  document.querySelector('#again').onclick = () => show(active);
  document.querySelector('[data-watch]').onclick = event => {
    if (event.metaKey || event.ctrlKey || !dialog.showModal) return;
    event.preventDefault();
    pause();
    grid.pause();
    dialog.showModal();
    full.currentTime = 0;
    play(full);
  };
  dialog.onclose = () => full.pause();
  dialog.onclick = event => { if (event.target === dialog) dialog.close(); };
  function assistantLink() {
    if (location.hash === '#assistant') {
      select('request', !reduced.matches);
      stage.scrollIntoView({block: 'center'});
    }
  }
  window.addEventListener('hashchange', assistantLink);
  assistantLink();
  if (!reduced.matches && 'IntersectionObserver' in window) {
    const observer = new IntersectionObserver(entries => {
      for (const e of entries) {
        const video = e.target === grid ? grid : clips.find(v => !v.hidden);
        if (!e.isIntersecting) video.pause();
        else if (!dialog.open && !video.ended) play(video);
      }
    }, {threshold: 0.35});
    observer.observe(grid);
    observer.observe(stage);
  }
})();
