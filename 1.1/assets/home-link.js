// The header's site name links to the landing page, as the logo beside it does (extra.homepage
// in mkdocs.yml). The theme shows the name as plain text, so this wraps it in the logo's link.
document.addEventListener('DOMContentLoaded', function () {
  var logo = document.querySelector('a.md-header__button.md-logo');
  var name = document.querySelector('.md-header__title .md-header__topic:first-child .md-ellipsis');
  if (!logo || !name || name.querySelector('a')) {
    return;
  }
  var link = document.createElement('a');
  link.href = logo.href;
  link.className = 'bylaw-home-link';
  link.textContent = name.textContent.trim();
  name.textContent = '';
  name.appendChild(link);
});
