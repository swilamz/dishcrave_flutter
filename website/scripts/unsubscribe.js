import { setupTokenPage } from './token-page.js?v=cf4';

const copy = {
  "en": {
    "lang": "العربية",
    "readyTitle": "Unsubscribe from the waitlist",
    "readyMsg": "Confirm below if you no longer want Dishcrave waitlist updates.",
    "action": "Unsubscribe",
    "loadingTitle": "Unsubscribing…",
    "loadingMsg": "This should only take a moment.",
    "okTitle": "You’re unsubscribed",
    "okMsg": "We’ve stopped sending waitlist updates to this address.",
    "usedTitle": "Link already used",
    "usedMsg": "This confirmation link has already been used. It does not change any later unsubscribe request.",
    "badTitle": "Invalid or expired link",
    "badMsg": "This link is invalid or has expired. Return to the website for next steps.",
    "errorTitle": "Couldn’t unsubscribe you",
    "errorMsg": "Check your connection and try again.",
    "retry": "Try again",
    "home": "Return to Dishcrave"
  },
  "ar": {
    "lang": "English",
    "readyTitle": "إلغاء الاشتراك من قائمة الانتظار",
    "readyMsg": "أكّد اختيارك إذا كنت لا ترغب في تلقي تحديثات قائمة الانتظار.",
    "action": "إلغاء الاشتراك",
    "loadingTitle": "جارٍ إلغاء الاشتراك…",
    "loadingMsg": "الموضوع هياخد لحظات.",
    "okTitle": "تم إلغاء اشتراكك",
    "okMsg": "وقفنا إرسال تحديثات قائمة الانتظار للبريد ده.",
    "usedTitle": "تم استخدام الرابط",
    "usedMsg": "تم استخدام رابط التأكيد بالفعل. لا يغيّر هذا الرابط أي طلب لاحق لإلغاء الاشتراك.",
    "badTitle": "رابط غير صالح أو منتهي الصلاحية",
    "badMsg": "الرابط غير صالح أو انتهت صلاحيته. عُد إلى الموقع لمعرفة الخطوات التالية.",
    "errorTitle": "ما قدرناش نلغي اشتراكك",
    "errorMsg": "اتأكّد من اتصالك وجرّب تاني.",
    "retry": "جرّب تاني",
    "home": "العودة إلى Dishcrave"
  }
};

setupTokenPage({ endpoint: '/api/waitlist/unsubscribe', successKey: 'unsubscribed', copy });
