import { secureUrl } from '../media/verification_templates.js';

const escapeHtml = value =>
  String(value ?? '').replace(/[&<>"']/g, c => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  }[c]));

export function buildWaitlistEmailTemplate({
  type,
  locale = 'en',
  recipientName = '',
  restaurantName = '',
  confirmUrl,
  unsubscribeUrl,
  logoUrl,
}) {
  const ar = locale === 'ar';
  const isBusiness = type === 'business_confirm';

  const safeConfirm = secureUrl(confirmUrl).toString();
  const safeUnsubscribe = secureUrl(unsubscribeUrl).toString();
  const safeLogo = secureUrl(logoUrl).toString();

  const subject = ar
    ? (isBusiness
        ? 'أكّد بريد مطعمك في قائمة انتظار Dishcrave للأعمال'
        : 'أكّد بريدك الإلكتروني للانضمام إلى قائمة انتظار Dishcrave')
    : (isBusiness
        ? 'Confirm your restaurant waitlist registration — Dishcrave'
        : 'Confirm your spot on the Dishcrave waitlist');

  const heading = ar
    ? (isBusiness ? 'شكرًا لاهتمامك بانضمام مطعمك إلى Dishcrave' : 'أنت على بُعد خطوة من الانضمام إلى Dishcrave')
    : (isBusiness ? 'Confirm your restaurant interest on Dishcrave' : 'One step to confirm your Dishcrave waitlist spot');

  const greeting = ar
    ? `مرحبًا${recipientName ? ` ${recipientName}` : ''}،`
    : `Hello${recipientName ? ` ${recipientName}` : ''},`;

  const bodyCopy = ar
    ? (isBusiness
        ? `استلمنا طلب تسجيل اهتمام "${restaurantName || 'مطعمك'}" في قائمة انتظار Dishcrave للأعمال. يُرجى تأكيد بريدك الإلكتروني عبر الزر أدناه حتى نتمكن من التواصل معك عند فتح باب الانضمام المبكر للمطاعم. ملاحظة: التسجيل في قائمة الانتظار لا يمنح توثيقًا تلقائيًا أو صلاحية إدارة لأي مطعم، وسيتم التحقق من الملكية لاحقًا عند الإطلاق.`
        : 'شكرًا لاهتمامك بتجربة Dishcrave! يُرجى تأكيد بريدك الإلكتروني عبر الزر أدناه لتفعيل تسجيلك في قائمة الانتظار. سنراسلك عند توفر الوصول المبكر للتطبيق.')
    : (isBusiness
        ? `We received your business interest registration for "${restaurantName || 'your restaurant'}" on Dishcrave. Please confirm your email address below so our team can reach out when early restaurant onboarding opens. Note: joining the business waitlist does not automatically verify or grant management access to any restaurant; ownership verification happens separately during onboarding.`
        : 'Thank you for your interest in Dishcrave! Please confirm your email address below to complete your waitlist registration. We will notify you when Dishcrave is ready for early access.');

  const buttonLabel = ar ? 'تأكيد البريد الإلكتروني' : 'Confirm Email Address';
  const nextSteps = ar
    ? 'ماذا بعد؟ سنحفظ مكانك في القائمة ولن نرسل لك رسائل متكررة. يمكنك إلغاء الاشتراك في أي وقت.'
    : 'What happens next? Once confirmed, your registration is active. We only send essential updates, and you can unsubscribe anytime.';
  const unsubscribeLabel = ar ? 'إلغاء الاشتراك من قائمة الانتظار' : 'Unsubscribe from waitlist';
  const teamSignoff = ar ? 'فريق Dishcrave' : 'The Dishcrave Team';

  const text = [
    greeting,
    bodyCopy,
    `${buttonLabel}: ${safeConfirm}`,
    nextSteps,
    `${unsubscribeLabel}: ${safeUnsubscribe}`,
    teamSignoff,
  ].join('\n\n');

  const html = `<!doctype html>
<html lang="${ar ? 'ar' : 'en'}" dir="${ar ? 'rtl' : 'ltr'}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>${escapeHtml(subject)}</title>
</head>
<body style="margin:0;background:#f4f1e8;color:#173033;font:16px/1.65 system-ui,-apple-system,Segoe UI,Roboto,Arial,sans-serif">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0">
    <tr>
      <td align="center" style="padding:28px 12px">
        <table role="presentation" width="600" style="width:100%;max-width:600px;background:#fffdf7;border-radius:20px;border:1px solid #e7e2d5" cellspacing="0" cellpadding="0">
          <tr>
            <td style="padding:36px 32px;text-align:${ar ? 'right' : 'left'}">
              <img src="${escapeHtml(safeLogo)}" width="170" alt="Dishcrave" style="max-width:170px;height:auto;display:block">
              <h1 style="font-size:26px;line-height:1.3;color:#055052;margin:28px 0 16px">${escapeHtml(heading)}</h1>
              <p style="margin:0 0 14px">${escapeHtml(greeting)}</p>
              <p style="margin:0 0 24px;line-height:1.75">${escapeHtml(bodyCopy)}</p>
              <p style="margin:28px 0">
                <a href="${escapeHtml(safeConfirm)}" style="display:inline-block;padding:15px 26px;background:#055052;color:#faf7ed;text-decoration:none;border-radius:12px;font-weight:700">${escapeHtml(buttonLabel)}</a>
              </p>
              <p style="margin:0 0 24px;padding:14px 16px;background:#f4f1e8;border-radius:12px;font-size:14px;color:#173033">${escapeHtml(nextSteps)}</p>
              <hr style="border:none;border-top:1px solid #e7e2d5;margin:24px 0">
              <p style="margin:0;font-size:13px;color:#647470">
                ${escapeHtml(teamSignoff)} · <a href="${escapeHtml(safeUnsubscribe)}" style="color:#055052">${escapeHtml(unsubscribeLabel)}</a>
              </p>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;

  return { subject, html, text };
}
