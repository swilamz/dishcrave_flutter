import { ownerAlertsEnabled, confirmedWaitlistTotal } from './owner-alerts.js';
import { readJson } from './security.js';

export const telegramWebhookPath = '/api/waitlist/telegram';
const webhookUrl = 'https://dishcrave-waitlist.abdoswilam79.workers.dev' + telegramWebhookPath;
const secretHeader = 'X-Telegram-Bot-Api-Secret-Token';
const oneDay = 86_400_000;

async function digest(text) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2,'0')).join('');
}

const webhookSecret = env => digest('dishcrave/telegram/commands/v1/' + env.WAITLIST_TELEGRAM_BOT_TOKEN);

function secretsMatch(expected, actual) {
  if (actual?.length !== expected.length) return false;
  let differences = 0;
  for (let i = 0; i < expected.length; i++) differences |= expected.charCodeAt(i) ^ actual.charCodeAt(i);
  return differences === 0;
}

export async function handleTelegramCommand(request, env) {
  const status = (code) => new Response(null,{status:code,headers:{'Cache-Control':'no-store'}});
  if (request.method !== 'POST' || !ownerAlertsEnabled(env)) return status(404);
  if (!secretsMatch(await webhookSecret(env), request.headers.get(secretHeader))) return status(403);
  const {message} = await readJson(request);
  const chatId = env.WAITLIST_TELEGRAM_CHAT_ID;
  if (message?.chat?.type !== 'private' || String(message.chat.id) !== chatId ||
      String(message.from?.id) !== chatId || message.text?.trim?.() !== '/total') return status(204);
  const total = await confirmedWaitlistTotal(env.DB);
  // Telegram executes this Bot API method using its authenticated webhook response.
  return Response.json({
    method:'sendMessage', chat_id:chatId,
    text:`Dishcrave waitlist\nTotal confirmed: ${total.toLocaleString('en-GB')}`,
  },{headers:{'Cache-Control':'no-store'}});
}

export async function registerTelegramWebhook(env, {
  now = Date.now(), fetchImpl = (url, options) => fetch(url, options),
} = {}) {
  if (!ownerAlertsEnabled(env)) return;
  const secret = await webhookSecret(env);
  const bindingHash = await digest(webhookUrl + '/' + secret);
  const current = await env.DB.prepare('SELECT binding_hash, registered_at FROM waitlist_telegram_webhook WHERE id=1').first();
  if (current?.binding_hash === bindingHash && now - current.registered_at < oneDay) return;
  const response = await fetchImpl(`https://api.telegram.org/bot${env.WAITLIST_TELEGRAM_BOT_TOKEN}/setWebhook`,{
    method:'POST', redirect:'manual', signal:AbortSignal.timeout(7000),
    headers:{'Content-Type':'application/json'},
    body:JSON.stringify({url:webhookUrl, secret_token:secret, allowed_updates:['message']}),
  });
  const result = await response.json().catch(() => null);
  if (!response.ok || result?.ok !== true || result.result !== true) {
    throw new Error('Telegram webhook registration failed');
  }
  await env.DB.prepare(`
    INSERT INTO waitlist_telegram_webhook(id,binding_hash,registered_at) VALUES (1,?,?)
    ON CONFLICT(id) DO UPDATE SET binding_hash=excluded.binding_hash, registered_at=excluded.registered_at
  `).bind(bindingHash,now).run();
}
