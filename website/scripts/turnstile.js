const sdkCallback = 'dishcraveTurnstileLoaded';
const scriptUrl = `https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=${sdkCallback}`;
let sdkLoad;

function loadSdk() {
  if (window.turnstile?.render) return Promise.resolve(window.turnstile);
  if (sdkLoad) return sdkLoad;
  sdkLoad = new Promise((resolve, reject) => {
    const script = document.createElement('script');
    const cleanup = () => {
      clearTimeout(timeout);
      if (window[sdkCallback] === ready) delete window[sdkCallback];
    };
    const fail = () => {
      cleanup();
      script.remove();
      reject(new Error('Turnstile unavailable'));
    };
    const ready = () => {
      if (typeof window.turnstile?.render !== 'function') return fail();
      cleanup();
      resolve(window.turnstile);
    };
    const timeout = setTimeout(fail, 10000);
    window[sdkCallback] = ready;
    script.src = scriptUrl;
    script.async = true;
    script.addEventListener('error', fail, { once: true });
    document.head.append(script);
  }).catch(error => {
    sdkLoad = undefined;
    throw error;
  });
  return sdkLoad;
}

export function warmTurnstile() {
  void loadSdk().catch(() => {});
}

// Each button invocation owns one widget and one single-use response. The
// widget is removed after submission so retries require a fresh challenge.
export async function withTurnstile(form, { siteKey, action, language }, submit) {
  let sdk, widget;
  const slot = form.querySelector('[data-turnstile]');
  if (!slot) throw Object.assign(new Error('Turnstile missing'), { code: 'challenge_unavailable' });
  try {
    sdk = await loadSdk();
  } catch {
    throw Object.assign(new Error('Turnstile unavailable'), { code: 'challenge_unavailable' });
  }
  slot.hidden = false;
  try {
    const token = await new Promise((resolve, reject) => {
      const settle = (fn, value) => {
        clearTimeout(timeout);
        fn(value);
      };
      const expired = () => settle(reject, Object.assign(
        new Error('Turnstile expired'), { code: 'challenge_expired' },
      ));
      const failed = () => settle(reject, Object.assign(
        new Error('Turnstile failed'), { code: 'challenge_unavailable' },
      ));
      const timeout = setTimeout(expired, 90000);
      try {
        widget = sdk.render(slot, {
          sitekey: siteKey,
          action,
          language,
          theme: 'auto',
          size: slot.clientWidth < 300 ? 'compact' : 'normal',
          appearance: 'interaction-only',
          retry: 'never',
          'refresh-expired': 'never',
          'refresh-timeout': 'never',
          'response-field': false,
          'before-interactive-callback': () => slot.scrollIntoView({ block: 'nearest' }),
          'expired-callback': expired,
          'timeout-callback': expired,
          'error-callback': failed,
          'unsupported-callback': failed,
          callback: value => typeof value === 'string' && value
            ? settle(resolve, value)
            : failed(),
        });
      } catch { failed(); }
    });
    return await submit(token);
  } finally {
    try {
      if (widget !== undefined) sdk.remove(widget);
    } catch {
      // A removed or timed-out widget must not mask the server response.
    } finally {
      slot.replaceChildren();
      slot.hidden = true;
    }
  }
}
