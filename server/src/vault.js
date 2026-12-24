import { failure, readBytes, readJson } from './http.js';

const MAX_RECORD = 1_500_000;
const MAX_PART = 1_100_000;
const MAX_PARTS = 100;
const MAX_ROWS = 50_000;
const MAX_BATCH = 200;
const MAX_BATCH_BYTES = 2_000_000;
const MAX_KEY_BYTES = 1000;
const MIN_ROUNDS = 600_000;
const MAX_ROUNDS = 10_000_000;
const PAGE_BYTES = 2_000_000;
const NAME = /^[\w:.-]{1,100}$/;
const KEY_ID = /^[\w-]{8,40}$/;
const BASE64 = /^[A-Za-z0-9+/]{16,200}={0,2}$/;

const done = (body = {}) => Response.json(body);
const matches = (pattern, value) =>
  typeof value === 'string' && pattern.test(value);

export class Vault {
  constructor(state, env) {
    this.sql = state.storage.sql;
    this.limit = Number(env.VAULT_LIMIT);
    this.atomic = (work) => state.storage.transactionSync(work);
    this.sql.exec(
      'CREATE TABLE IF NOT EXISTS meta (name TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    this.sql.exec(
      'CREATE TABLE IF NOT EXISTS records (id TEXT PRIMARY KEY, rev INTEGER NOT NULL, data TEXT)',
    );
    this.sql.exec('CREATE INDEX IF NOT EXISTS by_rev ON records (rev)');
    this.sql.exec(
      'CREATE TABLE IF NOT EXISTS files (name TEXT, part INTEGER, data BLOB NOT NULL, PRIMARY KEY (name, part))',
    );
    this.used = this.rows(
      `SELECT (SELECT COALESCE(SUM(LENGTH(data)), 0) FROM records) +
              (SELECT COALESCE(SUM(LENGTH(data)), 0) FROM files) AS used`,
    )[0].used;
  }

  rows(query, ...values) {
    return this.sql.exec(query, ...values).toArray();
  }

  meta(name) {
    return this.rows('SELECT value FROM meta WHERE name = ?', name)[0]?.value;
  }

  setMeta(name, value) {
    this.sql.exec('INSERT OR REPLACE INTO meta VALUES (?, ?)', name, value);
  }

  async fetch(request) {
    const { pathname, searchParams } = new URL(request.url);
    const [, , section = '', name = '', part = ''] = pathname.split('/');
    const action = `${request.method} ${section}`;
    switch (action) {
      case 'GET ':
        return done({
          key: JSON.parse(this.meta('key') ?? 'null'),
          used: this.used,
          limit: this.limit,
        });
      case 'DELETE ':
        return this.erase();
      case 'PUT key':
        return this.saveKey(await readJson(request, MAX_KEY_BYTES));
    }
    const keyId = this.keyId();
    if (!keyId || request.headers.get('X-Vault-Key') !== keyId) {
      return failure(409, 'key');
    }
    switch (action) {
      case 'GET changes':
        return this.changes(Number(searchParams.get('since')));
      case 'POST records':
        return this.saveRecords(await readJson(request, MAX_BATCH_BYTES));
      case 'GET files':
        return this.readPart(name, Number(part));
      case 'PUT files':
        return this.savePart(
          name,
          Number(part),
          await readBytes(request, MAX_PART),
        );
      case 'DELETE files':
        return this.removeFile(name);
      default:
        return failure(404, 'path');
    }
  }

  keyId() {
    return JSON.parse(this.meta('key') ?? 'null')?.id ?? null;
  }

  saveKey(key) {
    const { id, salt, rounds, locked } = key ?? {};
    if (
      !matches(KEY_ID, id) ||
      !matches(BASE64, salt) ||
      !matches(BASE64, locked) ||
      !Number.isInteger(rounds) ||
      rounds < MIN_ROUNDS ||
      rounds > MAX_ROUNDS
    ) {
      return failure(400, 'request');
    }
    if (this.meta('key')) return failure(409, 'key');
    this.setMeta('key', JSON.stringify({ id, salt, rounds, locked }));
    return done();
  }

  erase() {
    this.atomic(() => {
      for (const table of ['meta', 'records', 'files']) {
        this.sql.exec(`DELETE FROM ${table}`);
      }
    });
    this.used = 0;
    return done();
  }

  hasRoom(growth, rows) {
    if (growth <= 0 && !rows) return true;
    const { count } = this.rows(
      `SELECT (SELECT COUNT(*) FROM records) +
              (SELECT COUNT(*) FROM files) AS count`,
    )[0];
    return (
      count + rows <= MAX_ROWS &&
      (growth <= 0 || this.used + growth <= this.limit)
    );
  }

  changes(since) {
    if (!Number.isSafeInteger(since) || since < 0) {
      return failure(400, 'request');
    }
    const records = [];
    let size = 0;
    let more = false;
    let rev = since;
    for (const row of this.sql.exec(
      'SELECT id, rev, data FROM records WHERE rev > ? ORDER BY rev LIMIT ?',
      since,
      MAX_BATCH + 1,
    )) {
      size += row.data?.length ?? 0;
      if (
        records.length === MAX_BATCH ||
        (records.length && size > PAGE_BYTES)
      ) {
        more = true;
        break;
      }
      records.push({ id: row.id, data: row.data });
      rev = row.rev;
    }
    return done({ records, rev, more });
  }

  saveRecords(body) {
    const records = body?.records;
    if (
      !Array.isArray(records) ||
      records.length > MAX_BATCH ||
      !records.every(
        (record) =>
          matches(NAME, record?.id) &&
          (record.data === null ||
            (typeof record.data === 'string' &&
              record.data.length <= MAX_RECORD)),
      ) ||
      new Set(records.map(({ id }) => id)).size !== records.length
    ) {
      return failure(400, 'request');
    }
    let growth = 0;
    let added = 0;
    const changes = records.filter(({ id, data }) => {
      const [old] = this.rows(
        'SELECT LENGTH(data) AS size FROM records WHERE id = ?',
        id,
      );
      if (!old && data === null) return false;
      if (!old) added += 1;
      growth += (data?.length ?? 0) - (old?.size ?? 0);
      return true;
    });
    if (!this.hasRoom(growth, added)) return failure(413, 'full');
    this.atomic(() => {
      let rev = Number(this.meta('rev') ?? 0);
      for (const { id, data } of changes) {
        this.sql.exec(
          'INSERT OR REPLACE INTO records VALUES (?, ?, ?)',
          id,
          ++rev,
          data,
        );
      }
      this.setMeta('rev', String(rev));
    });
    this.used += growth;
    return done();
  }

  readPart(name, part) {
    const row = this.rows(
      'SELECT data FROM files WHERE name = ? AND part = ?',
      name,
      part,
    )[0];
    return row ? new Response(row.data) : failure(404, 'file');
  }

  savePart(name, part, data) {
    if (
      !NAME.test(name) ||
      !Number.isInteger(part) ||
      part < 0 ||
      part >= MAX_PARTS ||
      !data?.length
    ) {
      return failure(400, 'request');
    }
    const [old] = this.rows(
      'SELECT LENGTH(data) AS size FROM files WHERE name = ? AND part = ?',
      name,
      part,
    );
    const growth = data.length - (old?.size ?? 0);
    if (!this.hasRoom(growth, old ? 0 : 1)) return failure(413, 'full');
    this.sql.exec(
      'INSERT OR REPLACE INTO files VALUES (?, ?, ?)',
      name,
      part,
      data,
    );
    this.used += growth;
    return done();
  }

  removeFile(name) {
    const { size } = this.rows(
      'SELECT COALESCE(SUM(LENGTH(data)), 0) AS size FROM files WHERE name = ?',
      name,
    )[0];
    this.sql.exec('DELETE FROM files WHERE name = ?', name);
    this.used -= size;
    return done();
  }
}
