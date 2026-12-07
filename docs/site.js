const themeButton = document.querySelector('#theme-button');
const themeColor = document.querySelector('meta[name="theme-color"]');

function setTheme(theme) {
  const isLight = theme === 'light';
  document.documentElement.dataset.theme = theme;
  themeButton.firstElementChild.textContent = isLight ? '☾' : '☀';
  themeButton.setAttribute('aria-label', isLight ? 'Switch to dark theme' : 'Switch to light theme');
  themeColor.content = isLight ? '#f5f9fe' : '#081426';
}

try {
  if (localStorage.getItem('salat-tracker-site-theme') === 'light') setTheme('light');
} catch {
  // The theme control also works with storage disabled.
}
themeButton.hidden = false;
themeButton.addEventListener('click', () => {
  const theme = document.documentElement.dataset.theme === 'light' ? 'dark' : 'light';
  setTheme(theme);
  try { localStorage.setItem('salat-tracker-site-theme', theme); } catch {}
});

const galleryControls = document.querySelector('#gallery-controls');
const galleryButtons = [...galleryControls.querySelectorAll('button')];
function showGallery(platform) {
  for (const button of galleryButtons) {
    const selected = button.dataset.gallery === platform;
    button.setAttribute('aria-pressed', String(selected));
    document.getElementById(button.getAttribute('aria-controls')).hidden = !selected;
  }
}
showGallery('android');
galleryControls.hidden = false;
for (const button of galleryButtons) {
  button.addEventListener('click', () => showGallery(button.dataset.gallery));
}

const preview = document.querySelector('#preview');
const previewImage = preview.querySelector('img');
for (const link of document.querySelectorAll('[data-preview]')) {
  link.addEventListener('click', (event) => {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || !preview.showModal) return;
    event.preventDefault();
    previewImage.src = link.href;
    previewImage.alt = link.querySelector('img').alt;
    preview.querySelector('#preview-title').textContent = link.dataset.preview;
    preview.showModal();
  });
}
preview.addEventListener('click', (event) => {
  if (event.target === preview) {
    const bounds = preview.getBoundingClientRect();
    if (event.clientX < bounds.left || event.clientX > bounds.right ||
        event.clientY < bounds.top || event.clientY > bounds.bottom) preview.close();
  }
});
preview.addEventListener('close', () => previewImage.removeAttribute('src'));

// Infer the repository from its GitHub Pages address. A custom domain can
// supply a content value for <meta name="repository"> in index.html.
const owner = location.hostname.match(/^([a-z0-9-]+)\.github\.io$/i)?.[1];
const project = location.pathname.split('/').filter(Boolean)[0];
const githubRepository = owner
  ? 'https://github.com/' + owner + '/' + (project && project !== 'index.html' ? project : location.hostname)
  : document.querySelector('meta[name="repository"]')?.content;
if (githubRepository) {
  for (const link of document.querySelectorAll('[data-repo-path]')) {
    link.href = githubRepository + link.dataset.repoPath;
  }
} else {
  document.querySelector('#source-fallback').hidden = false;
}
