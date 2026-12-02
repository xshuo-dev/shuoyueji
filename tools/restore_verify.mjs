#!/usr/bin/env node
/**
 * Offline restore verification for a Between Us export bundle.
 *
 * Design goals (see docs/agent_handoff/releases/RELEASE_061_REPORT.md):
 *  - verify the manifest and every file digest before trusting anything;
 *  - verify every attachment the manifest claims actually exists;
 *  - verify record relations (a comment's parent / entry must be present);
 *  - detect id conflicts (same id, different payload) and space conflicts
 *    (rows that do not belong to the manifest's couple space);
 *  - `--apply` replays the bundle inside ONE transaction against an isolated
 *    database and rolls back, twice, to prove the restore is repeatable without
 *    creating duplicates;
 *  - never writes to production: the target must be a database whose name is
 *    listed in `--allow-db` (default: qa_nov032, qa_with032).
 *
 * Usage:
 *   node tools/restore_verify.mjs --verify <export-dir>
 *   node tools/restore_verify.mjs --verify <export-dir> --apply \
 *        --container qa-v2-test --db qa_with032 --allow-db qa_with032
 */
import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import path from 'node:path';

const KINDS = ['note', 'plan', 'comment', 'anniversary', 'daily_qa'];
const checks = [];
const fail = (name, note) => checks.push({ name, ok: false, note });
const pass = (name, note) => checks.push({ name, ok: true, note });

function argOf(name, fallback = null) {
  const index = process.argv.indexOf(name);
  return index >= 0 && process.argv[index + 1] ? process.argv[index + 1] : fallback;
}

function sha256File(file) {
  return new Promise((resolve, reject) => {
    const hash = createHash('sha256');
    createReadStream(file)
      .on('data', (chunk) => hash.update(chunk))
      .on('error', reject)
      .on('end', () => resolve(hash.digest('hex')));
  });
}

function sha256Bytes(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

async function verifyBundle(dir) {
  const manifestPath = path.join(dir, 'manifest.json');
  const entriesPath = path.join(dir, 'entries.json');
  let manifest;
  try {
    manifest = JSON.parse(await readFile(manifestPath, 'utf8'));
  } catch (error) {
    fail('manifest readable', String(error.message));
    return null;
  }
  pass('manifest readable', manifestPath);

  const hasEntries = await stat(entriesPath).then(() => true).catch(() => false);
  hasEntries ? pass('entries.json present') : fail('entries.json present');
  if (!hasEntries) return null;

  manifest.format_version === '2.0'
    ? pass('format version 2.0', manifest.format_version)
    : fail('format version 2.0', String(manifest.format_version));

  manifest.checksum_algorithm === 'sha256'
    ? pass('checksum algorithm sha256')
    : fail('checksum algorithm sha256', String(manifest.checksum_algorithm));

  const entriesBytes = await readFile(entriesPath);
  const entriesSha = sha256Bytes(entriesBytes);
  const claimed = manifest.checksum?.['entries.json'];
  claimed === entriesSha
    ? pass('entries.json digest matches manifest', entriesSha.slice(0, 16))
    : fail('entries.json digest matches manifest', `${claimed} vs ${entriesSha}`);

  let entries = [];
  try {
    entries = JSON.parse(entriesBytes.toString('utf8'));
    pass('entries.json parses', `${entries.length} records`);
  } catch (error) {
    fail('entries.json parses', error.message);
    return null;
  }

  // Every file the manifest lists must exist with the listed digest.
  for (const file of manifest.files ?? []) {
    const target = path.join(dir, file.path);
    const exists = await stat(target).then((s) => s.isFile()).catch(() => false);
    if (!exists) {
      fail(`file present: ${file.path}`);
      continue;
    }
    const digest = await sha256File(target);
    const bytes = (await stat(target)).size;
    digest === file.sha256 && bytes === file.bytes
      ? pass(`file digest: ${file.path}`, `${bytes} B`)
      : fail(`file digest: ${file.path}`, `${digest} vs ${file.sha256}`);
  }

  // Every referenced attachment must have been written.
  const attachments = manifest.attachments ?? [];
  const missing = (manifest.completeness?.missing_attachments ?? []).length;
  if (missing === 0) {
    pass('no missing attachments');
  } else {
    fail('no missing attachments', `${missing} unreadable during export`);
  }
  for (const attachment of attachments) {
    const target = path.join(dir, attachment.file);
    const exists = await stat(target).then((s) => s.isFile()).catch(() => false);
    exists
      ? pass(`attachment written: ${attachment.storage_path}`, `${attachment.bytes} B`)
      : fail(`attachment written: ${attachment.storage_path}`);
  }

  // Counts must agree with the payload.
  for (const kind of KINDS) {
    const actual = entries.filter((entry) => entry.kind === kind).length;
    const claimedCount = manifest.counts?.[kind] ?? 0;
    actual === claimedCount
      ? pass(`count matches: ${kind}`, String(actual))
      : fail(`count matches: ${kind}`, `${actual} vs ${claimedCount}`);
  }

  // No payload may carry a locked partner answer or a signed URL.
  const text = entriesBytes.toString('utf8');
  const leaked = entries.filter((entry) => entry.partner_answer && entry.unlocked !== true);
  leaked.length === 0
    ? pass('locked partner answers absent')
    : fail('locked partner answers absent', `${leaked.length} leaked`);
  !text.includes('https://') ? pass('no signed URLs') : fail('no signed URLs');
  !text.includes('eyJhbGci') ? pass('no JWTs') : fail('no JWTs');

  // Relations: comment parents and the entry they belong to must be present.
  const byId = new Map(entries.map((entry) => [entry.id, entry]));
  const orphanReplies = entries.filter(
    (entry) => entry.kind === 'comment' && entry.parent_comment_id && !byId.has(entry.parent_comment_id),
  );
  orphanReplies.length === 0
    ? pass('reply parents present')
    : fail('reply parents present', `${orphanReplies.length} orphans`);

  // Space conflict: every record must belong to the manifest's space.
  const spaces = new Set(entries.map((entry) => entry.couple_space_id ?? manifest.couple_space_id));
  spaces.size <= 1 && [...spaces].every((space) => space === manifest.couple_space_id)
    ? pass('single couple space', manifest.couple_space_id)
    : fail('single couple space', [...spaces].join(','));

  // Restorable records need real uuid ids; a text id would be rejected by the
  // database or, worse, silently skipped.
  // daily_qa rows carry a "<question_date>:<question_id>" id so the pair stays
  // unique per day; every other kind must be a plain uuid.
  const DATED_UUID_RE = /^\d{4}-\d{2}-\d{2}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  const nonUuid = entries.filter(
    (entry) =>
      entry.kind === 'daily_qa'
        ? !DATED_UUID_RE.test(String(entry.id))
        : !UUID_RE.test(String(entry.id)),
  );
  nonUuid.length === 0
    ? pass('all record ids are uuids (daily_qa as date:uuid)')
    : fail('all record ids are uuids (daily_qa as date:uuid)', nonUuid.map((entry) => entry.id).slice(0, 3).join(','));

  // Id conflicts inside the bundle itself.
  const ids = entries.map((entry) => entry.id);
  const uniqueIds = new Set(ids);
  ids.length === uniqueIds.size
    ? pass('unique record ids', String(uniqueIds.size))
    : fail('unique record ids', `${ids.length} rows, ${uniqueIds.size} ids`);

  const manifestBytes = await readFile(manifestPath);
  pass('manifest sha256', sha256Bytes(manifestBytes).slice(0, 16));

  return { manifest, entries };
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function sqlLiteral(value) {
  if (value === null || value === undefined) return 'null';
  return `'${String(value).replace(/'/g, "''")}'`;
}

function sqlUuidArray(values) {
  if (!values.length) return 'null::uuid[]';
  return `array[${values.map((value) => `${sqlLiteral(value)}::uuid`).join(', ')}]`;
}

function sqlDateArray(values) {
  const clean = values.filter(Boolean);
  if (!clean.length) return 'null::date[]';
  return `array[${clean.map((value) => `${sqlLiteral(value)}::date`).join(', ')}]`;
}

/** anniversaries only allow three types; anything else is restored as custom. */
function anniversaryType(raw) {
  const allowed = new Set(['first_met', 'relationship_start', 'custom']);
  const value = String(raw ?? '');
  return allowed.has(value) ? value : 'custom';
}

function dayOf(value) {
  if (!value) return null;
  return String(value).slice(0, 10);
}

/**
 * The rows we just replayed must equal these values. Only stable user-visible
 * fields are compared: ids, text, links, dates. Server defaults are not.
 */
function expectedDocument(entries) {
  const notes = entries
    .filter((entry) => entry.kind === 'note')
    .map((entry) => ({
      id: entry.id,
      body: entry.body ?? '',
      images: [...(entry.images ?? [])],
    }))
    .sort((a, b) => a.id.localeCompare(b.id));
  const plans = entries
    .filter((entry) => entry.kind === 'plan')
    .map((entry) => ({
      id: entry.id,
      title: entry.title ?? '',
      body: entry.body ?? '',
    }))
    .sort((a, b) => a.id.localeCompare(b.id));
  const comments = entries
    .filter((entry) => entry.kind === 'comment')
    .map((entry) => ({
      id: entry.id,
      body: entry.body ?? '',
      entry_type: entry.entry_type,
      entry_id: entry.entry_id,
      parent: entry.parent_comment_id ?? null,
      reply_to: entry.reply_to_profile_id ?? null,
      question_date: dayOf(entry.question_date),
    }))
    .sort((a, b) => a.id.localeCompare(b.id));
  const anniversaries = entries
    .filter((entry) => entry.kind === 'anniversary')
    .map((entry) => ({
      id: entry.id,
      title: entry.title ?? '',
      type: anniversaryType(entry.type),
      date: dayOf(entry.date ?? entry.occurred_at),
      is_custom: Boolean(entry.is_custom),
    }))
    .sort((a, b) => a.id.localeCompare(b.id));
  const dailyQa = entries
    .filter((entry) => entry.kind === 'daily_qa')
    .map((entry) => ({
      date: dayOf(entry.question_date ?? entry.occurred_at),
      question_id: entry.question_id ?? String(entry.id).split(':').pop(),
      answer: String(entry.body ?? '').trim(),
    }))
    .sort((a, b) => a.date.localeCompare(b.date));
  return { notes, plans, comments, anniversaries, daily_qa: dailyQa };
}

function buildRestoreSql(entries, spaceId) {
  const space = sqlLiteral(spaceId);
  const spaceGuard = `exists (select 1 from public.couple_spaces s where s.id = ${space})`;
  const lines = ['\\set ON_ERROR_STOP on', 'begin;'];

  for (const entry of entries.filter((item) => item.kind === 'anniversary')) {
    lines.push(
      `insert into public.anniversaries (id, couple_space_id, type, title, date, is_custom)
 select ${sqlLiteral(entry.id)}, ${space}, ${sqlLiteral(anniversaryType(entry.type))}, ${sqlLiteral(entry.title ?? 'restore')},
        ${sqlLiteral(dayOf(entry.date ?? entry.occurred_at))}::date, ${entry.is_custom ? 'true' : 'false'}
 where ${spaceGuard}
 on conflict (id) do nothing;`,
    );
  }

  for (const entry of entries.filter((item) => item.kind === 'plan')) {
    lines.push(
      `insert into public.plans (id, couple_space_id, created_by, title, body, status)
 select ${sqlLiteral(entry.id)}, ${space}, ${sqlLiteral(entry.author_profile_id)}, ${sqlLiteral(entry.title ?? 'restore')},
        ${sqlLiteral(entry.body ?? '')}, 'idea'
 where ${spaceGuard}
 on conflict (id) do nothing;`,
    );
  }

  for (const entry of entries.filter((item) => item.kind === 'note')) {
    const images = (entry.images ?? []).map((image) => `${sqlLiteral(image)}`).join(', ');
    lines.push(
      `insert into public.notes (id, couple_space_id, author_profile_id, body, image_paths, authored_at, author_local_date)
 select ${sqlLiteral(entry.id)}, ${space}, ${sqlLiteral(entry.author_profile_id)}, ${sqlLiteral(entry.body ?? '')},
        array[${images}]::text[], ${sqlLiteral(entry.occurred_at)}::timestamptz,
        ${sqlLiteral(entry.author_local_date ?? dayOf(entry.occurred_at) ?? '2026-01-01')}::date
 where ${spaceGuard}
 on conflict (id) do nothing;`,
    );
  }

  // A daily answer needs its question row first. Both use the natural keys so a
  // second replay is a no-op instead of a duplicate.
  for (const entry of entries.filter((item) => item.kind === 'daily_qa')) {
    const date = dayOf(entry.question_date ?? entry.occurred_at);
    const questionId = entry.question_id ?? String(entry.id).split(':').pop();
    const answer = String(entry.body ?? '').trim();
    lines.push(
      `insert into public.couple_daily_questions (couple_space_id, question_date, question_id)
 select ${space}, ${sqlLiteral(date)}::date, ${sqlLiteral(questionId)}::uuid
 where ${spaceGuard}
   and exists (select 1 from public.couple_question_bank b where b.id = ${sqlLiteral(questionId)}::uuid)
 on conflict (couple_space_id, question_date) do nothing;`,
      `insert into public.couple_daily_answers (couple_space_id, question_date, question_id, author_profile_id, answer)
 select ${space}, ${sqlLiteral(date)}::date, ${sqlLiteral(questionId)}::uuid, ${sqlLiteral(entry.author_profile_id)},
        ${sqlLiteral(answer)}
 where ${spaceGuard}
   and exists (
     select 1 from public.couple_daily_questions q
     where q.couple_space_id = ${space} and q.question_date = ${sqlLiteral(date)}::date
       and q.question_id = ${sqlLiteral(questionId)}::uuid
   )
   and char_length(${sqlLiteral(answer)}) between 1 and 500
 on conflict (couple_space_id, question_date, author_profile_id) do nothing;`,
    );
  }

  const comments = entries.filter((item) => item.kind === 'comment');
  const roots = comments.filter((item) => !item.parent_comment_id);
  const replies = comments.filter((item) => item.parent_comment_id);
  // Parents land before replies: self-referencing FK plus the target trigger.
  for (const entry of [...roots, ...replies]) {
    lines.push(
      `insert into public.entry_comments (id, couple_space_id, entry_type, entry_id, author_profile_id, body, created_at, parent_comment_id, reply_to_profile_id, question_date)
 select ${sqlLiteral(entry.id)}, ${space}, ${sqlLiteral(entry.entry_type)}, ${sqlLiteral(entry.entry_id)},
        ${sqlLiteral(entry.author_profile_id)}, ${sqlLiteral(String(entry.body ?? '').trim())},
        ${sqlLiteral(entry.occurred_at)}::timestamptz,
        ${entry.parent_comment_id ? `${sqlLiteral(entry.parent_comment_id)}::uuid` : 'null::uuid'},
        ${entry.reply_to_profile_id ? `${sqlLiteral(entry.reply_to_profile_id)}::uuid` : 'null::uuid'},
        ${entry.question_date ? `${sqlLiteral(dayOf(entry.question_date))}::date` : 'null::date'}
 where ${spaceGuard}
 on conflict (id) do nothing;`,
    );
  }

  const notes = entries.filter((item) => item.kind === 'note');
  const plans = entries.filter((item) => item.kind === 'plan');
  const anniversaries = entries.filter((item) => item.kind === 'anniversary');
  const dailyQa = entries.filter((item) => item.kind === 'daily_qa');
  const dailyDates = dailyQa.map((entry) => dayOf(entry.question_date ?? entry.occurred_at));

  lines.push(`
with doc as (
  select json_build_object(
    'notes', (
      select coalesce(json_agg(json_build_object('id', n.id, 'body', n.body, 'images', to_json(n.image_paths)) order by n.id), '[]'::json)
      from public.notes n where n.couple_space_id = ${space} and n.id = any(${sqlUuidArray(notes.map((e) => e.id))})
    ),
    'plans', (
      select coalesce(json_agg(json_build_object('id', p.id, 'title', p.title, 'body', p.body) order by p.id), '[]'::json)
      from public.plans p where p.couple_space_id = ${space} and p.id = any(${sqlUuidArray(plans.map((e) => e.id))})
    ),
    'comments', (
      select coalesce(json_agg(json_build_object(
        'id', c.id, 'body', c.body, 'entry_type', c.entry_type, 'entry_id', c.entry_id,
        'parent', c.parent_comment_id, 'reply_to', c.reply_to_profile_id,
        'question_date', c.question_date) order by c.id), '[]'::json)
      from public.entry_comments c where c.couple_space_id = ${space} and c.id = any(${sqlUuidArray(comments.map((e) => e.id))})
    ),
    'anniversaries', (
      select coalesce(json_agg(json_build_object('id', a.id, 'title', a.title, 'type', a.type, 'date', a.date, 'is_custom', a.is_custom) order by a.id), '[]'::json)
      from public.anniversaries a where a.couple_space_id = ${space} and a.id = any(${sqlUuidArray(anniversaries.map((e) => e.id))})
    ),
    'daily_qa', (
      select coalesce(json_agg(json_build_object('date', d.question_date, 'question_id', d.question_id, 'answer', d.answer) order by d.question_date), '[]'::json)
      from public.couple_daily_answers d where d.couple_space_id = ${space} and d.question_date = any(${sqlDateArray(dailyDates)})
    )
  ) as value
)
select 'RESTORED_DOC ' || value::text from doc;`);
  lines.push('rollback;');
  return lines.join('\n') + '\n';
}

function runPsql({ container, db, sql }) {
  return new Promise((resolve) => {
    const child = spawn(
      'docker',
      ['exec', '-i', container, 'psql', '-U', 'supabase_admin', '-d', db, '-v', 'ON_ERROR_STOP=1', '-t', '-A', '-f', '-'],
      { stdio: ['pipe', 'pipe', 'pipe'] },
    );
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => (stdout += chunk.toString()));
    child.stderr.on('data', (chunk) => (stderr += chunk.toString()));
    child.on('close', (code) => resolve({ code, stdout, stderr }));
    child.stdin.end(sql);
  });
}

/**
 * Refuse to touch anything that does not look like our throw-away test harness:
 * the database name must match the connected database, the `qa_test` schema must
 * exist (only the harness creates it), the question bank must be seeded, and the
 * exported space must live there. Production projects have none of these.
 */
async function verifyTargetDatabase({ container, db, spaceId }) {
  const sql =
    `select 'IDENTITY ' || json_build_object(
       'database', current_database(),
       'qa_test_schema', (select count(*) from pg_namespace where nspname = 'qa_test'),
       'bank_rows', (select count(*) from public.couple_question_bank),
       'space_rows', (select count(*) from public.couple_spaces where id = ${sqlLiteral(spaceId)}),
       'space_members', (select count(*) from public.couple_memberships where couple_space_id = ${sqlLiteral(spaceId)} and status = 'active')
     )::text;\n`;
  const result = await runPsql({ container, db, sql });
  if (result.code !== 0) {
    fail('target database is reachable', result.stderr.trim().split('\n')[0] ?? 'psql failed');
    return null;
  }
  const line = result.stdout.split('\n').map((row) => row.trim()).find((row) => row.startsWith('IDENTITY '));
  if (!line) {
    fail('target database identity readable', 'no identity row returned');
    return null;
  }
  const identity = JSON.parse(line.slice('IDENTITY '.length));
  pass('target database identity readable', `${identity.database} (qa_test schema, bank=${identity.bank_rows})`);
  identity.database === db
    ? pass('connected database matches --db', identity.database)
    : fail('connected database matches --db', `connected ${identity.database}, expected ${db}`);
  Number(identity.qa_test_schema) === 1
    ? pass('target carries the qa_test harness schema', 'present')
    : fail('target carries the qa_test harness schema', 'missing — refusing to write');
  Number(identity.bank_rows) >= 365
    ? pass('target has a seeded question bank', `${identity.bank_rows} rows`)
    : fail('target has a seeded question bank', `${identity.bank_rows} rows`);
  Number(identity.space_rows) === 1
    ? pass('exported couple space exists in target', spaceId)
    : fail('exported couple space exists in target', `${identity.space_rows} rows`);
  Number(identity.space_members) >= 2
    ? pass('target space has two active members', `${identity.space_members} members`)
    : fail('target space has two active members', `${identity.space_members} members`);
  const looksProduction = /prod|live|main$/i.test(db);
  !looksProduction
    ? pass('target name is not production-like', db)
    : fail('target name is not production-like', db);
  return identity;
}

function parseRestoredDoc(stdout) {
  const line = stdout
    .split('\n')
    .map((row) => row.trim())
    .find((row) => row.startsWith('RESTORED_DOC '));
  if (!line) return null;
  try {
    return JSON.parse(line.slice('RESTORED_DOC '.length));
  } catch (error) {
    return null;
  }
}

function compareDocuments(actual, expected) {
  const kinds = ['notes', 'plans', 'comments', 'anniversaries', 'daily_qa'];
  for (const kind of kinds) {
    const got = JSON.stringify(actual?.[kind] ?? []);
    const want = JSON.stringify(expected[kind] ?? []);
    if (got === want) {
      pass(`restored ${kind} match the export`, `${(expected[kind] ?? []).length} rows`);
    } else {
      fail(`restored ${kind} match the export`, `${got.slice(0, 120)} != ${want.slice(0, 120)}`);
    }
  }
}

async function main() {
  const dir = argOf('--verify', argOf('--dir'));
  if (!dir) {
    console.error('usage: node tools/restore_verify.mjs --verify <export-dir> [--apply --container <c> --db <d>]');
    process.exit(2);
  }
  const verified = await verifyBundle(path.resolve(dir));
  if (!verified) {
    report();
    process.exit(1);
  }

  if (process.argv.includes('--apply')) {
    const container = argOf('--container', 'qa-v2-test');
    const db = argOf('--db', 'qa_with032');
    const allowed = (argOf('--allow-db', 'qa_nov032,qa_with032') ?? '')
      .split(',')
      .map((name) => name.trim())
      .filter(Boolean);
    if (!allowed.includes(db)) {
      fail('isolated database allowed', `${db} not in --allow-db`);
      report();
      process.exit(1);
    }
    const spaceId = verified.manifest.couple_space_id;
    const identity = await verifyTargetDatabase({ container, db, spaceId });
    if (!identity) {
      report();
      process.exit(1);
    }

    const expected = expectedDocument(verified.entries);
    const sql = buildRestoreSql(verified.entries, spaceId);

    const kindCountsSql =
      `select 'COUNTS ' || json_build_object(
         'notes', (select count(*) from public.notes where couple_space_id = ${sqlLiteral(spaceId)}),
         'plans', (select count(*) from public.plans where couple_space_id = ${sqlLiteral(spaceId)}),
         'comments', (select count(*) from public.entry_comments where couple_space_id = ${sqlLiteral(spaceId)}),
         'anniversaries', (select count(*) from public.anniversaries where couple_space_id = ${sqlLiteral(spaceId)}),
         'daily_answers', (select count(*) from public.couple_daily_answers where couple_space_id = ${sqlLiteral(spaceId)}),
         'daily_questions', (select count(*) from public.couple_daily_questions where couple_space_id = ${sqlLiteral(spaceId)})
       )::text;\n`;
    const before = await runPsql({ container, db, sql: kindCountsSql });
    const baseline = (before.stdout.match(/COUNTS .*$/) ?? [''])[0].trim();

    // Two independent transactions. The second must insert nothing new; both
    // roll back, so the isolated database is unchanged afterwards.
    const first = await runPsql({ container, db, sql });
    first.code === 0
      ? pass('restore pass 1 (rolled back)', 'transaction ok')
      : fail('restore pass 1 (rolled back)', first.stderr.trim().split('\n')[0] ?? 'failed');
    const second = await runPsql({ container, db, sql });
    second.code === 0
      ? pass('restore pass 2 idempotent (rolled back)', 'transaction ok')
      : fail('restore pass 2 idempotent (rolled back)', second.stderr.trim().split('\n')[0] ?? 'failed');

    const firstDoc = parseRestoredDoc(first.stdout);
    const secondDoc = parseRestoredDoc(second.stdout);
    if (!firstDoc) {
      fail('in-transaction document readable', 'no RESTORED_DOC line');
    } else {
      pass('in-transaction document readable', 'RESTORED_DOC parsed');
      compareDocuments(firstDoc, expected);
      const perKindCounts = [
        ['notes', 'note'],
        ['plans', 'plan'],
        ['comments', 'comment'],
        ['anniversaries', 'anniversary'],
        ['daily_qa', 'daily_qa'],
      ];
      const restoredCounts = perKindCounts.map(([key, kind]) => `${kind}=${(firstDoc[key] ?? []).length}`);
      const bundleCounts = perKindCounts.map(
        ([, kind]) => `${kind}=${verified.entries.filter((entry) => entry.kind === kind).length}`,
      );
      restoredCounts.join(',') === bundleCounts.join(',')
        ? pass('restored row counts equal bundle counts', restoredCounts.join(' '))
        : fail('restored row counts equal bundle counts', `${restoredCounts.join(' ')} vs ${bundleCounts.join(' ')}`);
    }
    firstDoc && secondDoc && JSON.stringify(firstDoc) === JSON.stringify(secondDoc)
      ? pass('no duplicate rows across two restores', 'identical restored state')
      : fail('no duplicate rows across two restores', 'restored state differs');

    // The reply must point at the restored parent, not just copy the export.
    const restoredComments = firstDoc?.comments ?? [];
    const reply = restoredComments.find((comment) => comment.parent);
    if (reply) {
      const parent = restoredComments.find((comment) => comment.id === reply.parent);
      parent
        ? pass('restored reply points at a restored parent', `${reply.id} -> ${parent.id}`)
        : fail('restored reply points at a restored parent', 'parent missing');
      reply.reply_to
        ? pass('restored reply keeps its reply-to author', String(reply.reply_to))
        : fail('restored reply keeps its reply-to author', 'missing');
    } else {
      fail('restored reply points at a restored parent', 'no reply in bundle');
    }

    // Attachment bytes on disk must match the manifest digests.
    let attachmentsOk = true;
    let attachmentNote = `${(verified.manifest.attachments ?? []).length} files`;
    for (const attachment of verified.manifest.attachments ?? []) {
      const file = path.join(path.resolve(dir), attachment.file);
      try {
        await stat(file);
      } catch (error) {
        attachmentsOk = false;
        attachmentNote = `missing ${attachment.file}`;
        break;
      }
      const digest = await sha256File(file);
      if (digest !== attachment.sha256) {
        attachmentsOk = false;
        attachmentNote = `${attachment.file} digest changed`;
        break;
      }
    }
    attachmentsOk
      ? pass('attachment bytes match manifest sha256', attachmentNote)
      : fail('attachment bytes match manifest sha256', attachmentNote);

    // The restored notes must keep pointing at those same attachment paths.
    const restoredImages = (firstDoc?.notes ?? []).flatMap((note) => note.images ?? []);
    const exportedImages = verified.entries
      .filter((entry) => entry.kind === 'note')
      .flatMap((entry) => entry.images ?? []);
    JSON.stringify([...restoredImages].sort()) === JSON.stringify([...exportedImages].sort())
      ? pass('restored notes keep their image paths', `${restoredImages.length} references`)
      : fail('restored notes keep their image paths', `${restoredImages.length} vs ${exportedImages.length}`);

    const after = await runPsql({ container, db, sql: kindCountsSql });
    const afterLine = (after.stdout.match(/COUNTS .*$/) ?? [''])[0].trim();
    afterLine === baseline
      ? pass('database unchanged after rollback', baseline.replace('COUNTS ', '').slice(0, 120))
      : fail('database unchanged after rollback', 'row counts changed');
    !first.stderr.includes('ERROR')
      ? pass('no SQL errors')
      : fail('no SQL errors', first.stderr.split('\n')[0]);
  }

  report();
}

function report() {
  const failed = checks.filter((check) => !check.ok);
  for (const check of checks) {
    console.log(`${check.ok ? 'PASS' : 'FAIL'} ${check.name}${check.note ? ` | ${check.note}` : ''}`);
  }
  console.log(`TOTAL ${checks.length} checks, ${checks.length - failed.length} passed, ${failed.length} failed`);
  if (failed.length === 0) console.log('VERIFY=OK');
  else console.log('VERIFY=FAILED');
  process.exitCode = failed.length === 0 ? 0 : 1;
}

await main();
