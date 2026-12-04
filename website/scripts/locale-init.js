// Route to pre-localized HTML before the first paint. No storage requirement.
(() => {
  const url = new URL(location.href);
  const isArabic = url.pathname === '/ar/' || url.pathname === '/ar';
  const requested = url.searchParams.get('lang');
  let stored;
  try { stored = localStorage.getItem('dishcrave.website.locale'); } catch { /* optional */ }
  const locale = ['ar', 'en'].includes(requested) ? requested : isArabic ? 'ar' : ['ar','en'].includes(stored) ? stored : navigator.language?.toLowerCase().startsWith('ar') ? 'ar' : 'en';
  if ((locale === 'ar') !== isArabic) {
    url.pathname = locale === 'ar' ? '/ar/' : '/';
    url.searchParams.set('lang', locale);
    location.replace(url);
  }
})();
