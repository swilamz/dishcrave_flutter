import { setupTokenPage } from './token-page.js?v=cf4';
import { getWaitlistTarget } from './config.js?v=cf1';

const copy = {
  "en": {
    "lang": "العربية",
    "readyTitle": "Confirm your email",
    "readyMsg": "Confirm your email to join the Dishcrave waitlist.",
    "consent": "Send me occasional Dishcrave launch updates (optional).",
    "action": "Confirm email",
    "loadingTitle": "Confirming your email…",
    "loadingMsg": "This should only take a moment.",
    "okTitle": "You're on the list!",
    "okMsg": "Your email is confirmed. We’ll let you know when early access is available.",
    "usedTitle": "Email already confirmed",
    "usedMsg": "You’ve already confirmed your place on the waitlist.",
    "inactiveTitle": "You’re unsubscribed",
    "inactiveMsg": "Join the waitlist again to receive a fresh confirmation email.",
    "inactiveHome": "Join the waitlist again",
    "badTitle": "This link isn’t working",
    "badMsg": "Open the link from your email again or request a new one.",
    "expiredTitle": "This link has expired",
    "expiredMsg": "Request a new email to finish joining the waitlist.",
    "requestLink": "Request a new link",
    "errorTitle": "Couldn’t confirm your email",
    "errorMsg": "Check your connection and try again.",
    "retry": "Try again",
    "home": "Return to Dishcrave"
  },
  "ar": {
    "lang": "English",
    "readyTitle": "أكّد بريدك الإلكتروني",
    "readyMsg": "أكّد بريدك عشان تنضم لقائمة انتظار Dishcrave.",
    "consent": "عايز توصلني تحديثات Dishcrave وقت الإطلاق (اختياري).",
    "action": "تأكيد البريد الإلكتروني",
    "loadingTitle": "بنأكّد بريدك…",
    "loadingMsg": "الموضوع هياخد لحظات.",
    "okTitle": "أنت على القائمة!",
    "okMsg": "بريدك اتأكّد. هنتواصل معاك لما يتاح الوصول المبكر.",
    "usedTitle": "بريدك متأكّد بالفعل",
    "usedMsg": "أنت أكّدت مكانك على قائمة الانتظار قبل كده.",
    "inactiveTitle": "تم إلغاء اشتراكك في قائمة الانتظار",
    "inactiveMsg": "انضم إلى قائمة الانتظار مجددًا لتلقي رسالة تأكيد جديدة.",
    "inactiveHome": "انضم إلى قائمة الانتظار مجددًا",
    "badTitle": "الرابط مش شغّال",
    "badMsg": "افتح الرابط من الرسالة تاني أو اطلب رابط جديد.",
    "expiredTitle": "صلاحية الرابط انتهت",
    "expiredMsg": "اطلب رسالة جديدة عشان تكمّل التسجيل.",
    "requestLink": "اطلب رابط جديد",
    "errorTitle": "ما قدرناش نأكّد بريدك",
    "errorMsg": "اتأكّد من اتصالك وجرّب تاني.",
    "retry": "جرّب تاني",
    "home": "العودة إلى Dishcrave"
  }
};

const target = getWaitlistTarget();
if (target) {
  const connection = document.createElement('link');
  connection.rel = 'preconnect';
  connection.href = target.apiOrigin;
  connection.crossOrigin = 'anonymous';
  document.head.append(connection);
}

setupTokenPage({ endpoint: '/api/waitlist/confirm', successKey: 'confirmed', copy });
