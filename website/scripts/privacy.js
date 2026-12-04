const LOCALE_KEY = 'dishcrave.website.locale';
let saved;
try { saved = localStorage.getItem(LOCALE_KEY); } catch { /* Optional. */ }
const lang = new URLSearchParams(location.search).get('lang');
let locale = ['ar','en'].includes(lang) ? lang : ['ar','en'].includes(saved) ? saved : navigator.language?.startsWith('ar') ? 'ar' : 'en';
function render() {
  const ar = locale === 'ar';
  document.documentElement.lang = locale;
  document.documentElement.dir = ar ? 'rtl' : 'ltr';
  document.title = ar ? 'Dishcrave — إشعار الخصوصية' : 'Dishcrave — Privacy Notice';
  document.getElementById('lang-btn').textContent = ar ? 'English' : 'العربية';
  document.getElementById('lang-btn').lang = ar ? 'en' : 'ar';
  document.getElementById('privacy-en').hidden = ar;
  document.getElementById('privacy-ar').hidden = !ar;
}
document.getElementById('lang-btn').addEventListener('click', () => {
  locale = locale === 'en' ? 'ar' : 'en';
  try { localStorage.setItem(LOCALE_KEY, locale); } catch { /* Optional. */ }
  render();
});
render();
