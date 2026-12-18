import {randomBytes} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {telegramPrivateChat, telegramToken} from '../src/owner-alerts.js';

const root = fileURLToPath(new URL('../', import.meta.url));

async function call(botToken, method, body, seconds = 8) {
  let response;
  try {
    response = await fetch(`https://api.telegram.org/bot${botToken}/${method}`, {
      method:'POST', redirect:'error', signal:AbortSignal.timeout(seconds * 1000),
      headers:{'Content-Type':'application/json'}, body:JSON.stringify(body),
    });
  } catch {
    throw new Error(`Telegram did not respond to ${method}. Try again.`);
  }
  const data = await response.json().catch(() => null);
  if (data?.error_code === 409 && method === 'getUpdates') {
    throw new Error('Use a dedicated bot without a webhook or another running listener.');
  }
  if (!response.ok || data?.ok !== true) {
    throw new Error(`Telegram rejected ${method} (HTTP ${response.status}).`);
  }
  return data.result;
}

async function link() {
  let input = '';
  for await (const chunk of process.stdin.setEncoding('utf8')) input += chunk;
  const token = input.trim();
  if (!telegramToken.test(token)) throw new Error('The bot token format is invalid.');
  const bot = await call(token,'getMe',{});
  if (!/^[a-zA-Z0-9_]{4,64}$/.test(bot?.username ?? '')) throw new Error('Telegram did not return a bot username.');
  const code = randomBytes(18).toString('base64url');
  console.log(`Open your bot and press Start within five minutes:\nhttps://t.me/${bot.username}?start=${code}`);
  const deadline = Date.now() + 5 * 60_000;
  let offset;
  while (Date.now() < deadline) {
    const updates = await call(token,'getUpdates',{timeout:12, offset, allowed_updates:['message']},20);
    for (const {message, update_id} of updates) {
      offset = update_id + 1;
      const chat = message?.chat;
      if (chat?.type !== 'private' || chat.id !== message.from?.id ||
          message.text !== `/start ${code}` || !telegramPrivateChat.test(String(chat.id))) continue;
      const secrets = JSON.stringify({
        WAITLIST_TELEGRAM_BOT_TOKEN: token,
        WAITLIST_TELEGRAM_CHAT_ID: String(chat.id),
      });
      const uploaded = spawnSync(root + 'node_modules/.bin/wrangler',
        ['secret','bulk','--env','production'], {
          cwd:root, input:secrets, encoding:'utf8', stdio:['pipe','ignore','ignore'],
          env:{...process.env, WRANGLER_SEND_METRICS:'false'},
        });
      if (uploaded.status !== 0) throw new Error('Could not save the pair to Cloudflare. Check Wrangler sign-in and try again.');
      await call(token,'sendMessage',{
        chat_id:String(chat.id),
        text:'Dishcrave waitlist alerts are connected. You’ll get a private message when a signup is confirmed.',
      });
      console.log('Saved both Cloudflare secrets and sent a Telegram test message.');
      return;
    }
  }
  throw new Error('Pairing expired. Run the command again for a fresh link.');
}

link().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
