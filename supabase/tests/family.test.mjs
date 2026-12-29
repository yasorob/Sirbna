// Runs the migrations in an in-memory Postgres and checks the privacy rules.
//   npm ci --prefix supabase/tests && npm test --prefix supabase/tests
import { PGlite } from '@electric-sql/pglite';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';

const dir = new URL('../migrations/', import.meta.url);
const people = {
  mom: '00000000-0000-4000-8000-000000000001',
  sara: '00000000-0000-4000-8000-000000000002',
  stranger: '00000000-0000-4000-8000-000000000003',
};
const HOME = [24.7743, 46.6386];
const AWAY = [24.79, 46.66];
const north = (m) => [HOME[0] + m / 111195, HOME[1]];

let db;

beforeEach(async () => {
  db = new PGlite();
  // The parts that Supabase provides.
  await db.exec(`
    create role anon; create role authenticated;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('app.uid', true), '')::uuid $$;
    grant usage on schema auth, public to anon, authenticated;
    alter default privileges in schema public
      grant all on tables to anon, authenticated;
    alter default privileges in schema public
      grant execute on functions to anon, authenticated;
    create publication supabase_realtime;
  `);
  for (const id of Object.values(people)) {
    await db.query('insert into auth.users values ($1)', [id]);
  }
  for (const file of readdirSync(dir).sort()) {
    await db.exec(readFileSync(new URL(file, dir), 'utf8'));
  }
});

async function as(who, sql, params = []) {
  await db.query("select set_config('app.uid', $1, false)", [people[who] ?? '']);
  await db.exec(`set role ${who === 'anon' ? 'anon' : 'authenticated'}`);
  try {
    return (await db.query(sql, params)).rows;
  } finally {
    await db.exec('reset role');
  }
}

const go = (who, [lat, lng]) =>
  as(who, 'select update_location($1, $2, 50)', [lat, lng]);

async function family() {
  await as('mom', "select create_family('عيلتنا', 'أمي')");
  const [{ id, invite_code }] = await as('mom', 'select * from families');
  await as('sara', "select join_family($1, 'سارة')", [invite_code.toLowerCase()]);
  await as(
    'mom',
    "insert into places (family_id, name, lat, lng) values ($1, 'البيت', $2, $3)",
    [id, ...HOME],
  );
  return id;
}

test('family members see each other', async () => {
  await family();
  await go('sara', HOME);
  const rows = await as('mom', 'select name, lat from members order by name');
  assert.equal(rows.length, 2);
  assert.ok(rows.some((r) => r.name === 'سارة' && r.lat === HOME[0]));
});

test('a stranger sees nothing at all', async () => {
  await family();
  await go('sara', AWAY);
  await go('sara', HOME);
  await as('sara', 'select send_sos(1, 1)');
  for (const table of ['families', 'members', 'places', 'events', 'messages']) {
    assert.deepEqual(await as('stranger', `select * from ${table}`), [], table);
    await assert.rejects(as('anon', `select * from ${table}`), /permission/);
  }
});

test('a stranger cannot write into a family', async () => {
  const id = await family();
  await assert.rejects(
    as('stranger', "insert into places (family_id, name, lat, lng) values ($1, 'x', 0, 0)", [id]),
    /row-level security/,
  );
  await as('stranger', "update places set name = 'x'");
  await as('stranger', 'delete from places');
  const rows = await as('mom', 'select name from places');
  assert.deepEqual(rows, [{ name: 'البيت' }]);
  await assert.rejects(as('stranger', 'select send_sos()'), /not_in_family/);
});

test('nobody can fake a location, an event or a message', async () => {
  await family();
  for (const sql of [
    'update members set lat = 0, lng = 0',
    'delete from events',
    'delete from members',
    'insert into messages default values',
    "update families set invite_code = 'A'",
    'select * from private.presence',
    'select private.new_code()',
  ]) {
    await assert.rejects(as('sara', sql), /permission denied/, sql);
  }
});

test('functions are closed to people who are not signed in', async () => {
  await assert.rejects(as('anon', "select create_family('a', 'b')"), /permission/);
  await assert.rejects(as('anon', "select join_family('a', 'b')"), /permission/);
});

test('arriving and leaving are recorded once, despite GPS drift', async () => {
  await family();
  await go('sara', north(900));
  await go('sara', north(20));
  await go('sara', north(170));
  await go('sara', north(140));
  await go('sara', north(400));
  const rows = await as('mom', 'select type, place_name from events order by id');
  assert.deepEqual(rows.map((r) => r.type), ['arrived', 'left']);
  assert.equal(rows[0].place_name, 'البيت');
});

test('the first reading raises no event', async () => {
  await family();
  await go('sara', HOME);
  assert.deepEqual(await as('mom', 'select * from events'), []);
});

test('pausing erases the location and blocks new ones', async () => {
  await family();
  await go('sara', HOME);
  await as('sara', "select pause_sharing(now() + interval '1 hour')");
  await go('sara', AWAY);
  const read = async () =>
    (await as('mom', "select lat, lng, located_at from members where name = 'سارة'"))[0];
  assert.deepEqual(await read(), { lat: null, lng: null, located_at: null });
  await as('sara', 'select pause_sharing(null)');
  await go('sara', AWAY);
  assert.equal((await read()).lat, AWAY[0]);
  assert.deepEqual(await as('mom', 'select * from events'), []);
});

test('SOS works while paused', async () => {
  await family();
  await as('sara', "select pause_sharing(now() + interval '1 hour')");
  await as('sara', 'select send_sos($1, $2)', AWAY);
  const rows = await as('mom', 'select kind, member_name, lat from messages');
  assert.deepEqual(rows, [{ kind: 'sos', member_name: 'سارة', lat: AWAY[0] }]);
});

test('old, renewed and wrong invite codes do not work', async () => {
  await as('mom', "select create_family('عيلتنا', 'أمي')");
  const [{ invite_code: old }] = await as('mom', 'select invite_code from families');
  const [{ renew_invite: fresh }] = await as('mom', 'select renew_invite()');
  await assert.rejects(as('sara', "select join_family($1, 's')", [old]), /bad_code/);
  await assert.rejects(as('sara', "select join_family('', 's')"), /bad_code/);
  await db.exec("update families set invite_expires_at = now() - interval '1 day'");
  await assert.rejects(as('sara', "select join_family($1, 's')", [fresh]), /bad_code/);
});

test('history older than 30 days is hidden, then deleted', async () => {
  await family();
  await go('sara', AWAY);
  await go('sara', HOME);
  await db.exec("update events set created_at = now() - interval '31 days'");
  assert.deepEqual(await as('mom', 'select * from events'), []);
  await go('sara', AWAY);
  const { rows } = await db.query('select type from events');
  assert.deepEqual(rows, [{ type: 'left' }]);
});

test('leaving erases a person, and the last one erases the family', async () => {
  await family();
  await go('sara', AWAY);
  await go('sara', HOME);
  await as('sara', 'select leave_family()');
  assert.deepEqual(await as('sara', 'select * from members'), []);
  assert.deepEqual(await as('mom', 'select * from events'), []);
  await as('mom', 'select leave_family()');
  const { rows } = await db.query('select count(*)::int as n from families');
  assert.equal(rows[0].n, 0);
});

test('asking twice in a row is refused', async () => {
  await family();
  await as('mom', 'select ask_where()');
  await assert.rejects(as('mom', 'select ask_where()'), /too_soon/);
  await as('sara', "select send_reply('بالطريق')");
  const rows = await as('mom', 'select kind, body from messages order by id');
  assert.deepEqual(rows[1], { kind: 'reply', body: 'بالطريق' });
});

test('only the caller can cancel a call for help, and the family is told', async () => {
  await family();
  await as('sara', 'select send_sos(1, 1)');
  await as('mom', 'select cancel_sos()');
  const open = () =>
    as('mom', "select id from messages where kind = 'sos' and resolved_at is null");
  assert.equal((await open()).length, 1);
  await as('sara', 'select cancel_sos()');
  assert.equal((await open()).length, 0);
  const told = await as('mom', "select member_name from messages where kind = 'reply'");
  assert.deepEqual(told, [{ member_name: 'سارة' }]);
  await as('sara', 'select cancel_sos()');
  assert.equal((await as('mom', "select id from messages where kind = 'reply'")).length, 1);
  await assert.rejects(as('anon', 'select cancel_sos()'), /permission/);
});
