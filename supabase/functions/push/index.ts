// Sends alerts to iPhones and browsers while Sirbna is closed there.
//
// Only the database calls this, with a secret that it made itself. The keys
// that sign the alerts are made here on the first run and kept in the
// database, so nobody has to set anything up. The alert is encrypted for the
// one phone it goes to: Apple's or the browser's service can't read it.
import webpush from 'npm:web-push@3.6.7';
import { type Note, words } from './words.ts';

type Sub = { endpoint: string; p256dh: string; auth: string; english: boolean };
type Setup = { secret: string; public: string | null; private: string | null };

const url = Deno.env.get('SUPABASE_URL')!;
const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

async function ask<T>(name: string, values: unknown): Promise<T> {
  const answer = await fetch(`${url}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(values),
  });
  if (!answer.ok) throw new Error(`${name}: ${answer.status}`);
  const text = await answer.text();
  return (text ? JSON.parse(text) : null) as T;
}

let setup: Setup | undefined;

async function ready(): Promise<Setup> {
  if (setup?.private) return setup;
  setup = await ask<Setup>('push_setup', {});
  if (!setup.private) {
    const made = webpush.generateVAPIDKeys();
    setup = await ask<Setup>('push_setup', { new_public: made.publicKey, new_private: made.privateKey });
  }
  return setup;
}

function same(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (request) => {
  const keys = await ready();
  if (!same(request.headers.get('x-push-secret') ?? '', keys.secret)) {
    return new Response('no', { status: 401 });
  }
  const { subs, note } = await request.json() as { subs: Sub[]; note: Note | null };
  if (!note) return Response.json({ ready: true });
  const gone: string[] = [];
  const results = await Promise.all((subs ?? []).slice(0, 100).map(async (sub) => {
    const says = words(note, sub.english);
    if (!says) return 0;
    try {
      const sent = webpush.generateRequestDetails(
        { endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } },
        JSON.stringify(says),
        {
          vapidDetails: {
            subject: 'https://yasorob.github.io/Sirbna/',
            publicKey: keys.public!,
            privateKey: keys.private!,
          },
          // A call is over after 40 seconds. The rest can wait for a phone
          // that is off.
          TTL: note.kind === 'call' ? 40 : 3600,
          urgency: says.urgent ? 'high' : 'normal',
        },
      );
      const answer = await fetch(sent.endpoint, {
        method: 'POST',
        headers: sent.headers as Record<string, string>,
        body: sent.body,
      });
      await answer.body?.cancel();
      if (answer.status === 404 || answer.status === 410) gone.push(sub.endpoint);
      return answer.status;
    } catch (e) {
      console.error('not sent:', (e as Error).message);
      return -1;
    }
  }));
  if (gone.length) await ask('push_gone', { endpoints: gone });
  return Response.json({ results });
});
