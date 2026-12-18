// Generate a read-only query for Cloudflare's authenticated D1 Console.
// Never connects to a database, opens secrets, or retrieves contacts.
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';

export function metricsSql(mode) {
  if (!['staging', 'production'].includes(mode)) throw new Error('Choose staging or production');
  const config = JSON.parse(readFileSync(new URL('../wrangler.jsonc', import.meta.url), 'utf8')
    .replace(/^\s*\/\/.*$/gm, ''));
  const {vars} = config.env[mode];
  const caps = ['ADMISSION_LIMIT','RESEND_LIMIT','EMAIL_DAILY_LIMIT','EMAIL_MONTHLY_LIMIT']
    .map(key => Number(vars['WAITLIST_' + key]));
  if (!caps.every(value => Number.isSafeInteger(value) && value > 0)) throw new Error('Invalid budget');
  const [admit,resend,daily,monthly] = caps;
  return `-- ${mode} • private aggregate snapshot, UTC • run each SELECT separately
SELECT * FROM waitlist_owner_overview;
SELECT * FROM waitlist_owner_delivery;
SELECT
  max(0,${admit} - coalesce((SELECT hits FROM waitlist_rate_limits WHERE scope='admission_global'
    AND bucket='all' AND starts_at=unixepoch('now','start of day')*1000),0)) AS signup_remaining,
  max(0,${resend} - coalesce((SELECT hits FROM waitlist_rate_limits WHERE scope='resend_global'
    AND bucket='all' AND starts_at=unixepoch('now','start of day')*1000),0)) AS resend_remaining,
  max(0,${daily} - coalesce((SELECT day_attempts FROM waitlist_email_quota WHERE day=date('now')),0)) AS email_attempts_today_remaining,
  max(0,${monthly} - coalesce((SELECT month_attempts FROM waitlist_email_quota WHERE month=strftime('%Y-%m','now')),0)) AS email_attempts_month_remaining,
  (SELECT datetime(paused_until/1000,'unixepoch') FROM waitlist_email_quota WHERE paused_until>unixepoch()*1000) AS paused_until_utc;
SELECT * FROM waitlist_owner_conversions WHERE day>=date('now','-30 days') ORDER BY day DESC;
SELECT day,event,locale,campaign,hits FROM waitlist_metrics WHERE day>=date('now','-30 days') ORDER BY day DESC;`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) console.log(metricsSql(process.argv[2]));
