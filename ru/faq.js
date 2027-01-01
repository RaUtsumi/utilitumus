// Keep a question open when switching between the two local guides.
const language = document.querySelector('header .ru');
const other = language.getAttribute('href');
function followTopic() {
  const node = document.getElementById(location.hash.slice(1));
  language.href = other + (node ? location.hash : '');
  if (node?.matches('details')) {
    node.open = true;
    node.scrollIntoView();
  }
}
for (const question of document.querySelectorAll('details')) {
  question.addEventListener('toggle', () => {
    if (question.open) language.href = other + '#' + question.id;
    else if (language.hash === '#' + question.id) language.href = other;
  });
}
window.addEventListener('hashchange', followTopic);
followTopic();
