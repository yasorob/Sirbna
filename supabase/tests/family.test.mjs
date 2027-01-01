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
  // Someone who deleted the app has a new id when they open it again.
  newPhone: '00000000-0000-4000-8000-000000000004',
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
  const rows = await as('mom', "select kind, member_name, lat from messages where kind = 'sos'");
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
  assert.deepEqual(rows.at(-1), { kind: 'reply', body: 'بالطريق' });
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

const idOf = async (who, name) =>
  (await as(who, 'select id from members where name = $1', [name]))[0].id;

test('someone who deleted the app comes back as the same person', async () => {
  await family();
  await go('sara', AWAY);
  await go('sara', HOME);
  await as('sara', "select send_message('السلام عليكم')");
  await as('sara', "select update_profile('سارة', 3, 'bird', '+966500000000')");
  const [{ my_return_code: code }] = await as('sara', 'select my_return_code()');
  assert.equal((await as('sara', 'select my_return_code()'))[0].my_return_code, code);

  const typed = `${code.slice(0, 4)} ${code.slice(4)}`.toLowerCase();
  await as('newPhone', 'select rejoin_family($1)', [typed]);
  const rows = await as('mom', 'select id, name, color, avatar, phone, lat from members order by joined_at');
  assert.equal(rows.length, 2);
  assert.deepEqual(rows[1], {
    id: people.newPhone, name: 'سارة', color: 3, avatar: 'bird',
    phone: '+966500000000', lat: null,
  });
  // History and chat are still hers, and the old phone is out.
  assert.equal((await as('newPhone', 'select * from events where member_id = $1', [people.newPhone])).length, 1);
  assert.equal((await as('newPhone', "select * from messages where kind = 'text' and member_id = $1", [people.newPhone])).length, 1);
  assert.deepEqual(await as('sara', 'select * from members'), []);
});

test('the family can let back in someone who lost their code', async () => {
  await family();
  const sara = await idOf('mom', 'سارة');
  const [{ make_return_code: code }] = await as('mom', 'select make_return_code($1)', [sara]);
  await assert.rejects(as('stranger', 'select make_return_code($1)', [sara]), /not_in_family/);
  await db.exec("update private.return_codes set expires_at = now() - interval '1 minute'");
  await assert.rejects(as('newPhone', 'select rejoin_family($1)', [code]), /bad_code/);
  const [{ make_return_code: again }] = await as('mom', 'select make_return_code($1)', [sara]);
  await as('newPhone', 'select rejoin_family($1)', [again]);
  assert.equal(await idOf('mom', 'سارة'), people.newPhone);
  const told = await as('mom', "select body, extra from messages where kind = 'system' and body in ('return_code', 'returned')");
  assert.ok(told.length >= 3);
  await assert.rejects(as('mom', 'select * from private.return_codes'), /permission/);
});

test('only an admin manages the family, and there is always one', async () => {
  await family();
  const mom = people.mom;
  await assert.rejects(as('sara', 'select remove_member($1)', [mom]), /admin_only|not_allowed/);
  await assert.rejects(as('sara', "select rename_family('x')"), /admin_only|not_allowed/);
  await assert.rejects(as('mom', 'select remove_member($1)', [mom]), /not_yourself/);
  await as('mom', "select rename_family('سرب جديد')");
  assert.equal((await as('sara', 'select name from families'))[0].name, 'سرب جديد');
  // The only admin can't step down.
  await assert.rejects(as('mom', 'select set_admin($1, false)', [mom]), /last_admin/);
  assert.equal((await as('mom', 'select role from members where id = $1', [mom]))[0].role, 'admin');
  const [{ invite_code: before }] = await as('mom', 'select invite_code from families');
  await as('mom', 'select remove_member($1)', [people.sara]);
  assert.deepEqual(await as('sara', 'select * from members'), []);
  await assert.rejects(as('sara', "select join_family($1, 'سارة')", [before]), /bad_code/);
});

test('when the admin leaves, someone else takes over', async () => {
  await family();
  await as('mom', 'select leave_family()');
  const rows = await as('sara', 'select name, role from members');
  assert.deepEqual(rows, [{ name: 'سارة', role: 'admin' }]);
  const [note] = await as('sara', "select body, member_name from messages where body = 'left'");
  assert.equal(note.member_name, 'أمي');
});

test('chat: write, answer, react, read and delete', async () => {
  await family();
  const [{ send_message: first }] = await as('mom', "select send_message('مين يجيب الخبز؟')");
  const [{ send_message: second }] = await as('sara', "select send_message('أنا', $1)", [first]);
  await as('sara', "select react($1, '❤️')", [first]);
  await as('sara', "select react($1, '👍')", [first]);
  assert.deepEqual(await as('mom', 'select emoji from reactions'), [{ emoji: '👍' }]);
  await as('sara', 'select react($1, null)', [first]);
  assert.deepEqual(await as('mom', 'select emoji from reactions'), []);
  await as('mom', 'select mark_read($1)', [second]);
  await as('mom', 'select mark_read(1)');
  assert.equal(Number((await as('sara', 'select last_read from members where id = $1', [people.mom]))[0].last_read), Number(second));

  await assert.rejects(as('sara', 'select delete_message($1)', [first]), /not_yours/);
  await as('sara', 'select delete_message($1)', [second]);
  const [gone] = await as('mom', 'select body, deleted_at from messages where id = $1', [second]);
  assert.equal(gone.body, null);
  assert.ok(gone.deleted_at);
  await assert.rejects(as('mom', "select send_message('  ')"), /empty/);
});

test('a stranger cannot reach the chat or the calls', async () => {
  await family();
  const [{ send_message: id }] = await as('mom', "select send_message('سر')");
  await as('mom', "select react($1, '❤️')", [id]);
  const [{ start_call: call }] = await as('mom', "select start_call($1, 'offer')", [people.sara]);
  await as('stranger', "select create_family('غيرهم', 'غريب')");
  await as('stranger', "select react($1, '👍')", [id]);
  await assert.rejects(as('stranger', 'select delete_message($1)', [id]), /not_yours/);
  await assert.rejects(as('stranger', "select start_call($1, 'x')", [people.mom]), /not_in_family/);
  await assert.rejects(as('stranger', "select answer_call($1, 'x')", [call]), /call_over/);
  await as('stranger', 'select end_call($1)', [call]);
  assert.deepEqual(await as('stranger', "select * from messages where kind = 'text'"), []);
  assert.deepEqual(await as('stranger', 'select * from reactions'), []);
  assert.deepEqual(await as('stranger', 'select * from calls'), []);
  assert.equal((await as('mom', 'select status from calls'))[0].status, 'ringing');
  for (const sql of [
    "update members set role = 'admin'",
    "update calls set status = 'ended'",
    'delete from reactions',
    'select * from private.settings',
  ]) {
    await assert.rejects(as('sara', sql), /permission denied/, sql);
  }
});

test('a call rings, is answered, and leaves nothing behind', async () => {
  await family();
  const [{ start_call: call }] = await as('mom', "select start_call($1, 'offer')", [people.sara]);
  assert.equal((await as('sara', 'select offer from calls'))[0].offer, 'offer');
  await assert.rejects(as('mom', "select answer_call($1, 'x')", [call]), /call_over/);
  await as('sara', "select answer_call($1, 'answer')", [call]);
  assert.equal((await as('mom', 'select answer from calls'))[0].answer, 'answer');
  await as('mom', 'select end_call($1)', [call]);
  assert.deepEqual(await as('sara', 'select status, offer, answer from calls'), [
    { status: 'ended', offer: null, answer: null },
  ]);
  const [{ start_call: next }] = await as('mom', "select start_call($1, 'offer')", [people.sara]);
  await as('mom', 'select end_call($1)', [next]);
  assert.equal((await as('sara', 'select status from calls where id = $1', [next]))[0].status, 'missed');
  assert.ok((await as('mom', 'select ice_servers()'))[0].ice_servers.length);
});

test('calling someone who is on a call says busy', async () => {
  await family();
  const [{ invite_code }] = await as('mom', 'select invite_code from families');
  await as('stranger', "select join_family($1, 'خالد')", [invite_code]);
  await as('mom', "select start_call($1, 'o')", [people.sara]);
  await assert.rejects(as('stranger', "select start_call($1, 'o')", [people.sara]), /busy/);
});

test('a place can tell about arrivals only, and moving it is not news', async () => {
  await family();
  await as('mom', "update places set alert_on = 'arrived', icon = 'home', color = 2");
  await go('sara', AWAY);
  await go('sara', HOME);
  await go('sara', AWAY);
  const rows = await as('mom', 'select type, alert from events order by id');
  assert.deepEqual(rows, [
    { type: 'arrived', alert: true },
    { type: 'left', alert: false },
  ]);
  await as('mom', 'update places set lat = $1, lng = $2', AWAY);
  await go('sara', AWAY);
  assert.equal((await as('mom', 'select * from events')).length, 2);
});

test('a battery running low is told once', async () => {
  await family();
  const at = (battery) => as('sara', 'select update_location($1, $2, $3)', [...HOME, battery]);
  for (const level of [40, 15, 14, 9]) await at(level);
  const rows = await as('mom', "select extra from messages where body = 'battery'");
  assert.deepEqual(rows, [{ extra: '15' }]);
});

test('a photo is for the family only, and only its owner changes it', async () => {
  await family();
  const photo = `/9j/${'A'.repeat(400)}`;
  await as('sara', 'select set_photo($1)', [photo]);
  assert.deepEqual(
    await as('mom', 'select member_id, jpeg from photos'),
    [{ member_id: people.sara, jpeg: photo }],
  );
  const seen = await as('mom', 'select name from members where photo_at is not null');
  assert.deepEqual(seen, [{ name: 'سارة' }]);
  assert.deepEqual(await as('stranger', 'select * from photos'), []);
  await assert.rejects(as('anon', 'select * from photos'), /permission/);
  await assert.rejects(as('anon', 'select set_photo($1)', [photo]), /permission/);
  await assert.rejects(as('stranger', 'select set_photo($1)', [photo]));
  await assert.rejects(as('mom', "update photos set jpeg = '/9j/B'"), /permission/);
  await assert.rejects(as('mom', 'delete from photos'), /permission/);
});

test('a photo must be a small picture', async () => {
  await family();
  for (const bad of ['', '<script>', `/9j/${'A'.repeat(120000)}`]) {
    await assert.rejects(as('mom', 'select set_photo($1)', [bad]), /check/);
  }
});

test('a photo comes back with its person, and goes when they leave', async () => {
  await family();
  await as('sara', "select set_photo('/9j/AAAA')");
  const [{ my_return_code: code }] = await as('sara', 'select my_return_code()');
  await as('newPhone', 'select rejoin_family($1)', [code]);
  assert.deepEqual(await as('mom', 'select member_id from photos'), [
    { member_id: people.newPhone },
  ]);
  await as('newPhone', 'select set_photo(null)');
  assert.deepEqual(await as('mom', 'select * from photos'), []);
  await as('newPhone', "select set_photo('/9j/AAAA')");
  await as('newPhone', 'select leave_family()');
  assert.deepEqual(await as('mom', 'select * from photos'), []);
});

test('the last admin cannot step down, and changes are told', async () => {
  await family();
  const set = (who, member, on) =>
    as(who, 'select set_admin($1, $2)', [people[member], on]);
  await assert.rejects(set('mom', 'mom', false), /last_admin/);
  await assert.rejects(set('sara', 'sara', true), /admin_only/);
  await set('mom', 'sara', true);
  await set('mom', 'sara', true);
  await set('mom', 'mom', false);
  const lines = await as('mom', "select body, extra from messages where body like 'admin%' order by id");
  assert.deepEqual(lines, [
    { body: 'admin_on', extra: 'سارة' },
    { body: 'admin_off', extra: 'أمي' },
  ]);
  await as('sara', 'select leave_family()');
  const [mom] = await as('mom', 'select role from members');
  assert.equal(mom.role, 'admin');
});

test('nobody becomes an admin by making a return code for one', async () => {
  await family();
  const [{ invite_code }] = await as('mom', 'select invite_code from families');
  await as('stranger', "select join_family($1, 'خالد')", [invite_code]);
  const code = (who, member) => as(who, 'select make_return_code($1)', [people[member]]);
  // The only admin can still be let back in.
  assert.equal((await code('stranger', 'mom')).length, 1);
  await as('mom', 'select set_admin($1, true)', [people.sara]);
  await assert.rejects(code('stranger', 'mom'), /admin_only/);
  assert.equal((await code('sara', 'mom')).length, 1);
});

test('joining with a name that is already there points to coming back', async () => {
  await family();
  const [{ invite_code }] = await as('mom', 'select invite_code from families');
  await assert.rejects(as('newPhone', "select join_family($1, ' سارة ')", [invite_code]), /name_taken/);
  await as('newPhone', "select join_family($1, 'سارة الصغيرة')", [invite_code]);
});

test('a return code stays the same until its owner changes it', async () => {
  await family();
  const mine = async (who, f = 'my_return_code') =>
    Object.values((await as(who, `select ${f}()`))[0])[0];
  const code = await mine('sara');
  await as('newPhone', 'select rejoin_family($1)', [code]);
  assert.equal(await mine('newPhone'), code);
  // Also after coming back with a code that someone else made.
  const [{ make_return_code: once }] = await as('mom', 'select make_return_code($1)', [people.newPhone]);
  await as('sara', 'select rejoin_family($1)', [once]);
  assert.equal(await mine('sara'), code);
  await assert.rejects(as('stranger', 'select rejoin_family($1)', [once]), /bad_code/);
  assert.notEqual(await mine('sara', 'new_return_code'), code);
  await assert.rejects(as('stranger', 'select rejoin_family($1)', [code]), /bad_code/);
});

test('the last one to leave has a week to take the family back', async () => {
  const id = await family();
  const leave = async (who, keep) =>
    (await as(who, 'select leave_family($1)', [keep]))[0].leave_family;
  assert.equal(await leave('sara', true), null);
  await go('mom', HOME);
  const [{ invite_code }] = await as('mom', 'select invite_code from families');
  const code = await leave('mom', true);
  assert.match(code, /^[0-9A-F]{16}$/);
  // Nobody sees it or gets into it meanwhile, and the phone is free.
  assert.deepEqual(await as('mom', 'select * from families'), []);
  await assert.rejects(as('sara', "select join_family($1, 'سارة')", [invite_code]), /bad_code/);
  await as('mom', "select create_family('ثانية', 'أمي')");
  await assert.rejects(as('mom', 'select rejoin_family($1)', [code]), /already/);
  assert.equal(await leave('mom', false), null);
  assert.equal((await as('mom', 'select rejoin_family($1) as id', [code]))[0].id, id);
  const [me] = await as('mom', 'select name, role, lat from members');
  assert.deepEqual(me, { name: 'أمي', role: 'admin', lat: null });
  assert.equal((await as('mom', 'select * from places')).length, 1);
  // Too late.
  const again = await leave('mom', true);
  await db.query("update families set erase_at = now() - interval '1 minute'");
  await assert.rejects(as('mom', 'select rejoin_family($1)', [again]), /bad_code/);
  await db.query('select private.erase_closed()');
  assert.equal((await db.query('select * from families')).rows.length, 0);
});

test('an arrival right after a place was added counts', async () => {
  await as('mom', "select create_family('عيلتنا', 'أمي')");
  const [{ id, invite_code }] = await as('mom', 'select * from families');
  await as('sara', "select join_family($1, 'سارة')", [invite_code]);
  await go('sara', AWAY);
  await go('mom', HOME);
  await as('mom', "insert into places (family_id, name, lat, lng) values ($1, 'البيت', $2, $3)", [id, ...HOME]);
  await go('mom', HOME);
  await go('sara', HOME);
  const rows = await as('mom', 'select member_name, type from events');
  assert.deepEqual(rows, [{ member_name: 'سارة', type: 'arrived' }]);
});

async function withDevices() {
  // Supabase's own function, which sends to a Realtime topic.
  await db.exec(`create schema realtime; create table realtime.sent (topic text, private boolean);
    create function realtime.send(payload jsonb, event text, topic text, private boolean default true)
    returns void language sql as $$ insert into realtime.sent values (topic, private) $$;`);
  await family();
  const device = {};
  for (const who of ['mom', 'sara']) {
    [{ register_device: device[who] }] = await as(who, 'select register_device()');
  }
  const sync = async (who, ...place) => (await db.query('set role anon'), (await db.query(
    'select device_sync($1, $2, $3, $4) as v', [device[who].key, place[0] ?? null, place[1] ?? null, 60],
  ).finally(() => db.exec('reset role'))).rows[0].v);
  const woken = async () => {
    const { rows } = await db.query('delete from realtime.sent returning topic, private');
    assert.ok(rows.every((r) => r.private === false));
    return rows.map((r) => Object.keys(device).find((w) => r.topic === `device:${device[w].topic}`)).sort();
  };
  await woken();
  return { device, sync, woken };
}

test('a closed phone is woken, and told once', async () => {
  const { sync, woken } = await withDevices();
  await as('sara', "select send_message('وصلت؟')");
  assert.deepEqual(await woken(), ['mom']);
  const news = await sync('mom');
  assert.deepEqual(news.messages.map((m) => [m.kind, m.name, m.body]), [['text', 'سارة', 'وصلت؟']]);
  assert.deepEqual((await sync('mom')).messages, []);
  assert.deepEqual((await sync('sara')).messages, []);
});

test('a closed phone hears a call for help, and when it is over', async () => {
  const { sync, woken } = await withDevices();
  await as('sara', 'select send_sos($1, $2)', HOME);
  assert.deepEqual(await woken(), ['mom']);
  const first = await sync('mom');
  assert.equal(first.messages[0].kind, 'sos');
  assert.equal(first.open_sos.length, 1);
  await as('sara', 'select cancel_sos()');
  assert.ok((await woken()).includes('mom'));
  assert.deepEqual((await sync('mom')).open_sos, []);
});

test('a closed phone rings, and learns what it missed', async () => {
  const { sync, woken } = await withDevices();
  const [{ id }] = await as('sara', "select start_call($1, 'o') as id", [people.mom]);
  assert.deepEqual(await woken(), ['mom']);
  assert.equal((await sync('mom')).call.name, 'سارة');
  assert.equal((await sync('sara')).call, null);
  await as('sara', 'select end_call($1)', [id]);
  assert.deepEqual(await woken(), ['mom']);
  const after = await sync('mom');
  assert.equal(after.call, null);
  assert.deepEqual(after.missed, ['سارة']);
  assert.deepEqual((await sync('mom')).missed, []);
});

test('a closed phone still shares where it is, unless paused', async () => {
  const { sync, woken } = await withDevices();
  await sync('sara', ...AWAY);
  await sync('sara', ...HOME);
  assert.deepEqual(await woken(), ['mom']);
  const news = await sync('mom');
  assert.deepEqual(news.events.map((e) => [e.name, e.place, e.type]), [['سارة', 'البيت', 'arrived']]);
  await as('sara', "select pause_sharing(now() + interval '1 hour')");
  assert.ok((await sync('sara', ...AWAY)).paused_until);
  assert.equal((await as('mom', "select lat from members where name = 'سارة'"))[0].lat, null);
});

test('a device key does one thing, and ends with its phone', async () => {
  const { device, sync } = await withDevices();
  const again = (await as('sara', 'select register_device()'))[0].register_device;
  assert.deepEqual(again, device.sara);
  await assert.rejects(as('anon', 'select register_device()'), /permission/);
  await assert.rejects(as('mom', 'select * from private.devices'), /permission/);
  assert.equal((await as('anon', "select device_sync('nope') as v"))[0].v, null);
  const [{ my_return_code: code }] = await as('sara', 'select my_return_code()');
  await as('newPhone', 'select rejoin_family($1)', [code]);
  assert.equal(await sync('sara'), null);
  await as('mom', 'select forget_my_device()');
  assert.equal(await sync('mom'), null);
});

// Trips, meeting points, checks, routes and media -----------------------------

const notes = async (who = 'mom') => (await as(who,
  "select body, extra, member_name from messages where kind = 'system' and body not in ('joined', 'place_new') order by id",
)).map((r) => [r.body, r.extra]);

test('a trip is seen by the family, and ends on arrival', async () => {
  await family();
  await go('sara', AWAY);
  await as('sara', "select start_trip('الكوفي', $1, $2)", [24.80, 46.67]);
  assert.equal((await as('mom', 'select name from trips'))[0].name, 'الكوفي');
  assert.deepEqual(await as('stranger', 'select * from trips'), []);
  await go('sara', [24.795, 46.665]);
  assert.equal((await as('mom', 'select * from trips')).length, 1);
  await go('sara', [24.80, 46.67]);
  assert.equal((await as('mom', 'select * from trips')).length, 0);
  assert.deepEqual(await notes(), [['going', 'الكوفي'], ['got_there', 'الكوفي']]);
  await assert.rejects(as('sara', "select start_trip('x', 24.80, 46.67)"), /already_there/);
});

test('arriving at a saved place is told once', async () => {
  await family();
  await go('sara', AWAY);
  await as('sara', "select start_trip('البيت', $1, $2, 150)", HOME);
  await go('sara', HOME);
  assert.deepEqual(await notes(), [['going', 'البيت']]);
  assert.equal((await as('mom', "select * from events where type = 'arrived'")).length, 1);
});

test('a trip needs a shared location, and can be stopped', async () => {
  await family();
  await go('sara', AWAY);
  await as('sara', "select start_trip('x', 24.9, 46.9)");
  await as('sara', 'select stop_trip()');
  assert.equal((await as('mom', 'select * from trips')).length, 0);
  await as('sara', "select pause_sharing(now() + interval '1 hour')");
  await assert.rejects(as('sara', "select start_trip('x', 24.9, 46.9)"), /paused/);
});

test('a meeting point: who is coming, and who may end it', async () => {
  await family();
  await as('sara', "select set_meetup('الحديقة', 24.8, 46.7, now() + interval '2 hours')");
  await as('mom', 'select answer_meetup(false)');
  assert.deepEqual((await as('mom', 'select coming from meet_answers order by coming')).map((r) => r.coming), [false, true]);
  assert.match((await notes())[0][1], /^الحديقة\|\d+$/);
  assert.deepEqual(await as('stranger', 'select * from meetups'), []);
  await assert.rejects(as('stranger', 'select answer_meetup(true)'), /not_in_family/);
  await assert.rejects(as('mom', "select set_meetup('x', 1, 1, now() - interval '1 day')"), /bad_time/);
  const plans = (await as('mom', 'select plans() as p'))[0].p;
  assert.equal(plans.meetup.name, 'الحديقة');
  assert.equal(Object.keys(plans.answers).length, 2);
  assert.equal((await as('stranger', 'select plans() as p'))[0]?.p ?? null, null);
  await as('mom', 'select end_meetup()'); // an admin
  assert.equal((await as('sara', 'select * from meetups')).length, 0);
  assert.equal((await as('sara', 'select * from meet_answers')).length, 0);
  await as('mom', "select set_meetup('البيت', 1, 1)");
  await assert.rejects(as('sara', 'select end_meetup()'), /not_yours/);
  await as('mom', 'select end_meetup()');
  await assert.rejects(as('sara', 'select answer_meetup(true)'), /meetup_over/);
});

test('says who has not arrived, once, and only on its days', async () => {
  await family();
  const sara = await idOf('mom', 'سارة');
  const [{ id: place }] = await as('mom', 'select id from places');
  await go('sara', AWAY);
  await as('mom', "select save_check($1, $2, '07:30', '{1,2,3,4,5,6,7}', 'Asia/Riyadh')", [sara, place]);
  // 07:30 in Riyadh is 04:30 UTC. Today, so that the location counts as fresh.
  const now = new Date();
  const local = new Date(now.getTime() + 3 * 3600e3).toISOString();
  const due = local.slice(11, 16);
  await db.query('update checks set due = $1, last_day = null', [due]);
  await db.exec('select private.run_checks(); select private.run_checks();');
  assert.deepEqual(await notes(), [['late', `البيت|${due}`]]);
  await go('sara', HOME);
  await db.exec('update checks set last_day = null; select private.run_checks()');
  assert.equal((await notes()).length, 1);
  // Not today's day.
  const today = new Date(local).getUTCDay() || 7;
  await go('sara', AWAY);
  await db.exec('delete from events');
  await db.query('update checks set last_day = null, days = $1', [[(today % 7) + 1]]);
  await db.exec('select private.run_checks()');
  assert.equal((await notes()).length, 1);
  // A phone that has gone quiet is not said to be somewhere else.
  await db.query("update checks set days = $1", [[today]]);
  await db.exec("update members set located_at = now() - interval '2 hours'; select private.run_checks()");
  assert.equal((await notes())[1][0], 'late_unknown');
  await assert.rejects(as('mom', "select save_check($1, $2, '07:30', '{1}', 'Nowhere/Land')", [sara, place]), /bad_time/);
  await assert.rejects(as('stranger', "select save_check($1, $2, '07:30', '{1}', 'Asia/Riyadh')", [sara, place]), /not_in_family/);
  const [{ id }] = await as('sara', 'select id from checks');
  await as('mom', 'select delete_check($1)', [id]);
  assert.equal((await as('mom', 'select * from checks')).length, 0);
});

test('a route is kept only for who turned it on, and goes with it', async () => {
  await family();
  const sara = await idOf('mom', 'سارة');
  const day = [new Date(Date.now() - 3600e3), new Date(Date.now() + 3600e3)];
  const route = async (who) => (await as(who, 'select route_of($1, $2, $3) as r', [sara, ...day]))[0].r;
  await go('sara', HOME);
  await assert.rejects(route('mom'), /not_shared/);
  await as('sara', 'select set_route_sharing(true)');
  assert.deepEqual(await route('mom'), []);
  const drive = (at, speed) => as('sara', 'select update_location($1, $2, 50, $3)', [...at, speed]);
  await drive(HOME, 0);
  await drive(north(10), 0); // too close to count
  await drive(north(900), 72);
  const points = await route('mom');
  assert.equal(points.length, 2);
  assert.deepEqual(points[1].slice(2), [Number(north(900)[0].toFixed(5)), HOME[1], 72]);
  await assert.rejects(route('stranger'), /not_in_family/);
  await as('sara', 'select set_route_sharing(false)');
  await as('sara', 'select set_route_sharing(true)');
  assert.deepEqual(await route('mom'), []);
});

test('speeding is told after two readings, and not again right away', async () => {
  await family();
  await as('sara', 'select set_route_sharing(true)');
  await assert.rejects(as('sara', 'select set_speed_limit(120)'), /admin_only|not_allowed/);
  await as('mom', 'select set_speed_limit(120)');
  const drive = (m, speed) => as('sara', 'select update_location($1, $2, 50, $3)', [...north(m), speed]);
  await drive(0, 110);
  await drive(500, 150);
  assert.deepEqual(await notes(), []);
  await drive(1000, 141);
  await drive(1500, 150);
  assert.deepEqual(await notes(), [['speed', '141']]);
});

test('photos and voice notes stay in the family, and go when deleted', async () => {
  await family();
  const [{ id }] = await as('sara', "select send_media('voice', 'QUJD', 7) as id");
  const [row] = await as('mom', 'select kind, body, media, seconds from messages where id = $1', [id]);
  assert.deepEqual(row, { kind: 'text', body: '🎤', media: 'voice', seconds: 7 });
  const get = async (who) => (await as(who, 'select get_media($1) as d', [id]))[0].d;
  assert.equal(await get('mom'), 'QUJD');
  assert.equal(await get('stranger'), null);
  await assert.rejects(as('mom', "select send_media('photo', repeat('A', 700001))"), /too_big/);
  await as('sara', 'select delete_message($1)', [id]);
  assert.equal(await get('mom'), null);
  await assert.rejects(as('mom', 'select * from private.media'), /permission/);
});

test('what no longer counts is tidied away', async () => {
  await family();
  await as('sara', 'select set_route_sharing(true)');
  await go('sara', HOME);
  await as('sara', "select start_trip('x', 24.9, 46.9)");
  await as('sara', "select set_meetup('x', 1, 1)");
  await as('sara', "select send_media('photo', 'QUJD')");
  await db.exec(`
    update private.route_points set at = at - interval '31 days';
    update trips set started_at = now() - interval '13 hours';
    update meetups set expires_at = now() - interval '1 minute';
    update private.media set created_at = now() - interval '31 days';
    select private.tidy_plans();
  `);
  for (const t of ['private.route_points', 'trips', 'meetups', 'meet_answers', 'private.media']) {
    assert.equal((await db.query(`select * from ${t}`)).rows.length, 0, t);
  }
});

test('alerts for iPhones go to the right people, and never block', async () => {
  await family();
  await db.exec(`create schema net; create table net.sent (body jsonb, headers jsonb);
    create function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer)
    returns bigint language sql as $$ insert into net.sent values (body, headers) returning 1::bigint $$;`);
  const sent = async () => (await db.query('delete from net.sent returning body, headers')).rows;
  const save = (who, url, chat = true) => as(who, 'select save_push($1, $2, $3, false, true, $4)', [url, 'k', 'a', chat]);
  await assert.rejects(save('mom', 'https://evil.example/x'), /check/);
  await assert.rejects(save('mom', 'https://evil.example/web.push.apple.com/'), /check/);
  await assert.rejects(save('stranger', 'https://web.push.apple.com/x'), /not_in_family/);
  await save('mom', 'https://web.push.apple.com/mom', false);
  await as('mom', "select send_message('x')");
  assert.equal((await sent()).length, 0); // nobody else has one
  await as('sara', "select send_message('hello')");
  assert.equal((await sent()).length, 0); // mom turned chat alerts off
  await as('sara', 'select send_sos(1, 1)');
  const [sos] = await sent();
  assert.deepEqual([sos.body.note.kind, sos.body.note.name, sos.body.subs[0].endpoint], ['sos', 'سارة', 'https://web.push.apple.com/mom']);
  assert.ok(sos.headers['x-push-secret'].length >= 64);
  await go('sara', AWAY); await go('sara', HOME);
  assert.equal((await sent())[0].body.note.type, 'arrived');
  await as('sara', 'select start_call($1, $2)', [people.mom, 'o']);
  assert.equal((await sent())[0].body.note.kind, 'call');
  for (const f of ['push_setup()', "push_gone('{}')"]) {
    await assert.rejects(as('mom', `select ${f}`), /permission/);
  }
  await db.exec('drop table net.sent');
  await as('sara', 'select send_sos(1, 1)');
  assert.equal((await as('mom', "select * from messages where kind = 'sos'")).length, 2);
  assert.equal((await db.query("select public.push_setup('P', 'S') as s")).rows[0].s.public, 'P');
  assert.equal((await db.query("select public.push_setup('X', 'Y') as s")).rows[0].s.public, 'P');
  assert.equal((await as('mom', 'select push_key() as k'))[0].k, 'P');
});

test('the widgets of a closed phone see the family, and ask', async () => {
  const { device, woken } = await withDevices();
  await go('sara', HOME);
  await as('sara', "select start_trip('الكوفي', 24.9, 46.9)");
  await woken();
  const look = async (key) => (await as('anon', 'select device_family($1) as f', [key]))[0]?.f ?? null;
  const f = await look(device.mom.key);
  assert.equal(f.name, 'عيلتنا');
  const sara = f.people.find((p) => !p.me);
  assert.deepEqual([sara.name, sara.place, sara.way, 'lat' in sara], ['سارة', 'البيت', 'الكوفي', false]);
  assert.equal(await look('nope'), null);
  const ask = async (key) => (await as('anon', 'select device_ask($1) as a', [key]))[0].a;
  assert.equal(await ask(device.mom.key), 'asked');
  assert.deepEqual(await woken(), ['sara']);
  assert.equal(await ask(device.mom.key), 'asked');
  assert.equal((await as('mom', "select * from messages where kind = 'ask'")).length, 1);
  assert.equal(await ask('nope'), null);
});

test('a child changes nothing of the family, until an admin allows it', async () => {
  const id = await family();
  const add = (who) => as(who, "insert into places (family_id, name, lat, lng) values ($1, 'مكان', 24.7, 46.6)", [id]);
  const child = people.sara;
  await assert.rejects(as('sara', "select set_role($1, 'child')", [people.mom]), /admin_only/);
  await as('mom', "select set_role($1, 'child')", [child]);
  await assert.rejects(add('sara'), /row-level security/);
  assert.equal((await as('sara', "update places set name = 'x' returning id")).length, 0);
  assert.equal((await as('sara', 'delete from places returning id')).length, 0);
  for (const what of ["renew_invite()", "leave_family()", "rename_family('x')", `make_return_code('${people.mom}')`, `remove_member('${people.mom}')`]) {
    await assert.rejects(as('sara', `select ${what}`), /not_allowed/, what);
  }
  await assert.rejects(as('sara', "select set_rights($1, array['places'])", [child]), /admin_only/);
  await as('mom', "select set_rights($1, array['places'])", [child]);
  await add('sara');
  await assert.rejects(as('mom', "select set_rights($1, array['fly'])", [child]), /check/);
  // Another role starts afresh.
  await as('mom', "select set_role($1, 'member')", [child]);
  assert.equal((await as('mom', 'select rights from members where id = $1', [child]))[0].rights, null);
  await as('sara', 'select leave_family()');
});

test('an admin can keep someone from leaving, and let them again', async () => {
  await family();
  const set = (rights) => as('mom', 'select set_rights($1, $2)', [people.sara, rights]);
  await set(['places', 'meet']);
  await assert.rejects(as('sara', 'select leave_family()'), /not_allowed/);
  await set(null);
  await as('sara', 'select leave_family()');
});

test('a deputy helps, but not against the ones who run the family', async () => {
  await three();
  await as('mom', "select set_role($1, 'deputy')", [people.sara]);
  await as('sara', "select rename_family('بيتنا')");
  await assert.rejects(as('sara', 'select remove_member($1)', [people.mom]), /admin_only/);
  await assert.rejects(as('sara', "select set_role($1, 'child')", [people.stranger]), /admin_only/);
  await assert.rejects(as('stranger', 'select make_return_code($1)', [people.sara]), /admin_only/);
  await as('sara', 'select remove_member($1)', [people.stranger]);
  await assert.rejects(as('mom', "select set_role($1, 'child')", [people.mom]), /last_admin/);
  // The deputy takes over when the admin leaves.
  await as('mom', 'select leave_family()');
  assert.equal((await as('sara', 'select role from members'))[0].role, 'admin');
});

test('everyone hears about a place that is added, changed or deleted', async () => {
  const id = await family();
  const lines = async () =>
    (await as('sara', "select member_name, body, extra from messages where body like 'place%' order by id"))
      .map((m) => [m.member_name, m.body, m.extra].join(' '));
  await as('mom', "insert into places (family_id, name, lat, lng) values ($1, 'المدرسة', 24.7, 46.6)", [id]);
  await as('sara', "update places set name = 'مدرستي' where name = 'المدرسة'");
  await as('sara', "update places set radius = 300 where name = 'مدرستي'");
  await as('mom', "delete from places where name = 'مدرستي'");
  // The first one is made with the family.
  assert.deepEqual((await lines()).slice(1), [
    'أمي place_new المدرسة', 'سارة place_changed مدرستي', 'أمي place_gone مدرستي',
  ]);
  // A family that closes takes its places along without a word.
  await as('mom', "insert into places (family_id, name, lat, lng) values ($1, 'البقالة', 24.7, 46.6)", [id]);
  await as('sara', 'select leave_family()');
  await as('mom', 'select leave_family()');
});

test('a home screen can say that all is well, and shows the last lines', async () => {
  await three();
  const [{ d }] = await as('mom', 'select register_device() as d');
  const key = d.key;
  const say = async (k, word) => (await as('anon', 'select device_say($1, $2) as a', [k, word]))[0].a;
  assert.equal(await say(key, '#fine'), 'said');
  assert.equal(await say(key, '#fine'), 'said');
  assert.equal(await say('nope', '#fine'), null);
  await assert.rejects(say(key, 'anything'), /unknown_word/);
  const said = await as('sara', "select member_name, body from messages where kind = 'reply'");
  assert.deepEqual(said.map((m) => m.body), ['#fine']);
  await direct('sara', 'stranger', 'xyzzy');
  const [{ f }] = await as('anon', 'select device_family($1) as f', [key]);
  assert.equal(f.lines.at(-1).body, '#fine');
  assert.equal(f.lines.at(-1).mine, true);
  assert.ok(!JSON.stringify(f).includes('xyzzy'));
});

// Private chat ---------------------------------------------------------------

/** Mom is the admin. Dad is in the family too, and must see nothing. */
async function three() {
  const id = await family();
  const [{ invite_code }] = await as('mom', 'select invite_code from families');
  await as('stranger', "select join_family($1, 'أبوي')", [invite_code]);
  return id;
}
const direct = async (from, to, body) =>
  Number((await as(from, 'select send_direct($1, $2) as id', [people[to], body]))[0].id);

test('only the two of them see a private message, not even an admin', async () => {
  await three();
  const id = await direct('sara', 'stranger', 'سر');
  for (const who of ['sara', 'stranger']) {
    assert.deepEqual((await as(who, 'select id, body from direct')).map((r) => [Number(r.id), r.body]), [[id, 'سر']]);
  }
  assert.deepEqual(await as('mom', 'select * from direct'), []);
  assert.deepEqual(await as('newPhone', 'select * from direct'), []);
  await assert.rejects(as('anon', 'select * from direct'), /permission/);
  assert.ok(!(await as('mom', 'select body from messages')).some((r) => r.body === 'سر'));
  await assert.rejects(as('mom', 'select delete_message($1)', [id]), /not_yours/);
  await assert.rejects(as('stranger', 'select delete_message($1)', [id]), /not_yours/);
  await as('mom', "select react($1, '👍')", [id]);
  assert.deepEqual(await as('stranger', 'select sender_emoji, receiver_emoji from direct'), [{ sender_emoji: null, receiver_emoji: null }]);
});

test('private messages stay inside the family, and are only written by the function', async () => {
  const id = await family();
  await as('stranger', "select create_family('ثانية', 'غريب')");
  await assert.rejects(direct('stranger', 'mom', 'x'), /not_in_family/);
  await assert.rejects(direct('mom', 'stranger', 'x'), /not_in_family/);
  await assert.rejects(direct('mom', 'mom', 'x'), /not_in_family/);
  await assert.rejects(direct('mom', 'sara', '  '), /empty/);
  await assert.rejects(as('mom', "insert into direct (family_id, sender, receiver, kind, body) values ($1, $2, $3, 'text', 'x')", [id, people.sara, people.mom]), /permission/);
  await direct('mom', 'sara', 'x');
  await assert.rejects(as('sara', "update direct set body = 'y'"), /permission/);
  await assert.rejects(as('mom', 'select private.device_sync(null, null, null, null, null)'), /permission/);
  await assert.rejects(as('mom', 'select * from private.direct_media'), /permission/);
});

test('private photos, answers, reactions, reading and deleting', async () => {
  await three();
  const [{ id }] = await as('sara', "select send_direct($1, media => 'photo', data => 'AAAA') as id", [people.stranger]);
  const get = async (who) => (await as(who, 'select get_media($1) as d', [id]))[0].d;
  assert.equal(await get('stranger'), 'AAAA');
  assert.equal(await get('sara'), 'AAAA');
  assert.equal(await get('mom'), null);
  await assert.rejects(as('sara', "select send_direct($1, media => 'photo')", [people.stranger]), /empty/);
  await as('stranger', "select react($1, '❤️')", [id]);
  await as('sara', 'select mark_direct_read($1, 999999)', [people.stranger]);
  assert.equal((await as('sara', 'select read_at from direct'))[0].read_at, null);
  await as('stranger', 'select mark_direct_read($1, $2)', [people.sara, id]);
  const [row] = await as('sara', 'select * from direct');
  assert.equal(row.receiver_emoji, '❤️');
  assert.ok(row.read_at);
  // An answer can't point into someone else's conversation.
  const other = await direct('mom', 'sara', 'من أمي');
  await as('sara', 'select send_direct($1, $2, $3)', [people.stranger, 'رد', id]);
  await as('sara', 'select send_direct($1, $2, $3)', [people.stranger, 'رد', other]);
  assert.deepEqual((await as('stranger', "select reply_to from direct where body = 'رد' order by id")).map((r) => r.reply_to && Number(r.reply_to)), [Number(id), null]);
  await as('sara', 'select delete_message($1)', [id]);
  assert.equal(await get('stranger'), null);
  assert.equal((await as('stranger', 'select body from direct where id = $1', [id]))[0].body, null);
  // The family's own chat still works through the same functions.
  const [{ m }] = await as('mom', "select send_message('للكل') as m");
  await as('sara', "select react($1, '👍')", [m]);
  assert.equal((await as('mom', 'select * from reactions')).length, 1);
  await as('mom', 'select delete_message($1)', [m]);
});

test('a private message only wakes the one it is for', async () => {
  const { sync, woken } = await withDevices();
  await direct('sara', 'mom', 'بيننا');
  assert.deepEqual(await woken(), ['mom']);
  const news = await sync('mom');
  assert.deepEqual(news.messages, []);
  assert.deepEqual(news.direct.map((m) => [m.kind, m.name, m.body]), [['text', 'سارة', 'بيننا']]);
  assert.deepEqual((await sync('mom')).direct, []);
  assert.deepEqual((await sync('sara')).direct, []);
});

test('the alert of an iPhone goes to one person too', async () => {
  await three();
  await db.exec(`create schema net; create table net.sent (body jsonb);
    create function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer)
    returns bigint language sql as $$ insert into net.sent values (body) returning 1::bigint $$;`);
  for (const who of ['mom', 'stranger']) {
    await as(who, "select save_push($1, 'k', 'a', false, true, true)", [`https://web.push.apple.com/${who}`]);
  }
  await direct('sara', 'stranger', 'سر');
  const { rows } = await db.query('select body from net.sent');
  assert.equal(rows.length, 1);
  assert.deepEqual(rows[0].body.subs.map((s) => s.endpoint), ['https://web.push.apple.com/stranger']);
  assert.deepEqual(rows[0].body.note, { kind: 'text', name: 'سارة', body: 'سر', private: true });
});

test('a code made by someone else does not open old private messages', async () => {
  await three();
  await direct('sara', 'stranger', 'قديمة');
  const [{ id: photo }] = await as('sara', "select send_direct($1, media => 'photo', data => 'AAAA') as id", [people.stranger]);
  const [{ code }] = await as('mom', 'select make_return_code($1) as code', [people.sara]);
  await as('newPhone', 'select rejoin_family($1)', [code]);
  assert.deepEqual(await as('newPhone', 'select * from direct'), []);
  assert.equal((await as('newPhone', 'select get_media($1) as d', [photo]))[0].d, null);
  assert.equal((await as('stranger', 'select * from direct')).length, 2);
  await as('stranger', 'select send_direct($1, $2)', [people.newPhone, 'جديدة']);
  assert.deepEqual((await as('newPhone', 'select body from direct')).map((r) => r.body), ['جديدة']);
  // Nor does the person's own code, once the other one was used to get to it.
  const [{ mine }] = await as('newPhone', 'select my_return_code() as mine');
  await as('sara', 'select rejoin_family($1)', [mine]);
  assert.equal((await as('sara', 'select * from direct')).length, 1);
});

test('a person’s own code brings the private chat back, and leaving erases it', async () => {
  await three();
  await direct('sara', 'stranger', 'باقية');
  const [{ code }] = await as('sara', 'select my_return_code() as code');
  await as('newPhone', 'select rejoin_family($1)', [code]);
  assert.equal((await as('newPhone', 'select body from direct'))[0].body, 'باقية');
  await as('newPhone', 'select leave_family()');
  assert.deepEqual((await db.query('select * from direct')).rows, []);
});

test('old private messages go', async () => {
  await three();
  await direct('sara', 'stranger', 'قديمة');
  await as('sara', 'select send_direct($1, at_lat => 1, at_lng => 1)', [people.stranger]);
  await as('sara', "select send_direct($1, media => 'voice', data => 'AAAA', seconds => 4)", [people.stranger]);
  await db.exec("update direct set created_at = now() - interval '31 days'; update private.direct_media set created_at = now() - interval '31 days'");
  assert.deepEqual((await as('stranger', 'select body from direct order by id')).map((r) => r.body), ['قديمة', '🎤']);
  await db.exec('select private.tidy_plans()');
  assert.equal((await db.query('select * from private.direct_media')).rows.length, 0);
  assert.equal((await db.query('select * from direct')).rows.length, 2);
  await db.exec("update direct set created_at = now() - interval '181 days'; select private.tidy_plans()");
  assert.equal((await db.query('select * from direct')).rows.length, 0);
});
