import { setupTokenPage } from './token-page.js?v=6';

const copy = {
  "en": {
    "lang": "العربية",
    "readyTitle": "Unsubscribe from the waitlist",
    "readyMsg": "Stop emails for this waitlist. If you joined both lists, your other subscription stays active.",
    "action": "Unsubscribe",
    "loadingTitle": "Unsubscribing…",
    "loadingMsg": "This should only take a moment.",
    "okTitle": "You’re unsubscribed",
    "okMsg": "We’ve stopped emails for this waitlist.",
    "usedTitle": "Link already used",
    "usedMsg": "This link has already been used. To change a newer signup, open its latest email.",
    "badTitle": "Invalid or expired link",
    "badMsg": "Open the unsubscribe link in your latest Dishcrave email.",
    "errorTitle": "Couldn’t unsubscribe you",
    "errorMsg": "Check your connection and try again.",
    "retry": "Try again",
    "home": "Return to Dishcrave"
  },
  "ar": {
    "lang": "English",
    "readyTitle": "إلغاء الاشتراك من قائمة الانتظار",
    "readyMsg": "هنوقّف رسايل القائمة دي. لو مشترك في القايمتين، اشتراكك التاني هيفضل زي ما هو.",
    "action": "إلغاء الاشتراك",
    "loadingTitle": "جارٍ إلغاء الاشتراك…",
    "loadingMsg": "الموضوع هياخد لحظات.",
    "okTitle": "تم إلغاء اشتراكك",
    "okMsg": "وقّفنا رسايل القائمة دي.",
    "usedTitle": "تم استخدام الرابط",
    "usedMsg": "الرابط ده اتستخدم قبل كده. لو سجّلت تاني، افتح آخر إيميل وصلك.",
    "badTitle": "رابط غير صالح أو منتهي الصلاحية",
    "badMsg": "افتح رابط إلغاء الاشتراك في آخر إيميل من Dishcrave.",
    "errorTitle": "ما قدرناش نلغي اشتراكك",
    "errorMsg": "اتأكّد من اتصالك وجرّب تاني.",
    "retry": "جرّب تاني",
    "home": "العودة إلى Dishcrave"
  }
};

setupTokenPage({ endpoint: '/api/waitlist/unsubscribe', successKey: 'unsubscribed', copy });
