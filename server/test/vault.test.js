import assert from 'node:assert/strict';
import { test } from 'node:test';

import { Vault } from '../src/vault.js';
import { storage } from './storage.js';

const KEY = {
  id: 'abcdefghijkl',
  salt: 'c2FsdHNhbHRzYWx0c2FsdA==',
  rounds: 600000,
  locked: 'bG9ja2VkbG9ja2VkbG9ja2Vk',
};

function open(limit = 10_000) {
  const vault = new Vault({ storage: storage() }, { VAULT_LIMIT: String(limit) });
  return async (method, path, body, key = KEY.id) => {
    const response = await vault.fetch(
      new Request(`https://auvia/vault${path}`, {
        method,
        headers: { 'X-Vault-Key': key },
        body: body instanceof Uint8Array || !body ? body : JSON.stringify(body),
      }),
    );
    return { status: response.status, response };
  };
}

const json = async ({ response }) => response.json();

test('keeps one key until everything is erased', async () => {
  const send = open();
  assert.equal((await json(await send('GET', ''))).key, null);
  assert.equal((await send('GET', '/changes')).status, 409);
  assert.equal((await send('PUT', '/key', KEY)).status, 200);
  assert.equal((await send('PUT', '/key', { ...KEY, id: 'otherkey1' })).status, 409);
  assert.equal((await json(await send('GET', ''))).key.salt, KEY.salt);
  assert.equal((await send('GET', '/changes', null, 'otherkey1')).status, 409);

  await send('POST', '/records', { records: [{ id: 'item:1', data: 'abc' }] });
  assert.equal((await send('DELETE', '')).status, 200);
  const info = await json(await send('GET', ''));
  assert.deepEqual([info.key, info.used], [null, 0]);
});

test('returns only what changed, page by page', async () => {
  const send = open();
  await send('PUT', '/key', KEY);
  const save = (records) => send('POST', '/records', { records });
  await save([
    { id: 'item:1', data: 'a' },
    { id: 'item:2', data: 'b' },
  ]);
  const first = await json(await send('GET', '/changes?since=0'));
  assert.deepEqual(first.records, [
    { id: 'item:1', data: 'a' },
    { id: 'item:2', data: 'b' },
  ]);
  await save([{ id: 'item:1', data: null }]);
  const second = await json(await send('GET', `/changes?since=${first.rev}`));
  assert.deepEqual(second.records, [{ id: 'item:1', data: null }]);

  const many = (from) =>
    Array.from({ length: 150 }, (_, i) => ({ id: `t:${from + i}`, data: 'x' }));
  await save(many(0));
  await save(many(150));
  const page = await json(await send('GET', `/changes?since=${second.rev}`));
  assert.deepEqual([page.records.length, page.more], [200, true]);
  const rest = await json(await send('GET', `/changes?since=${page.rev}`));
  assert.deepEqual([rest.records.length, rest.more], [100, false]);
});

test('removing records that were never stored takes no space', async () => {
  const send = open();
  await send('PUT', '/key', KEY);
  const records = [{ id: 'item:1', data: null }];
  assert.equal((await send('POST', '/records', { records })).status, 200);
  const page = await json(await send('GET', '/changes?since=0'));
  assert.deepEqual([page.records, page.rev], [[], 0]);
});

test('stores files in parts and counts the space', async () => {
  const send = open(1000);
  await send('PUT', '/key', KEY);
  const part = new Uint8Array(400).fill(7);
  assert.equal((await send('PUT', '/files/a.jpg/0', part)).status, 200);
  assert.equal((await send('PUT', '/files/a.jpg/1', part)).status, 200);
  assert.equal((await send('PUT', '/files/a.jpg/1', part)).status, 200);
  assert.equal((await send('PUT', '/files/b.jpg/0', part)).status, 413);
  assert.equal(
    (await send('POST', '/records', {
      records: [{ id: 'item:1', data: 'x'.repeat(300) }],
    })).status,
    413,
  );
  const { response } = await send('GET', '/files/a.jpg/1');
  assert.deepEqual(new Uint8Array(await response.arrayBuffer()), part);
  assert.equal((await send('GET', '/files/a.jpg/2')).status, 404);
  await send('DELETE', '/files/a.jpg');
  assert.equal((await json(await send('GET', ''))).used, 0);
  assert.equal((await send('PUT', '/files/b.jpg/0', part)).status, 200);
});

test('refuses malformed requests', async () => {
  const send = open();
  for (const change of [
    { id: '' },
    { id: 5 },
    { salt: '<script>' },
    { rounds: 1 },
    { rounds: 1e12 },
    { locked: 'x'.repeat(2000) },
  ]) {
    const key = { ...KEY, ...change };
    assert.equal((await send('PUT', '/key', key)).status, 400);
  }
  const { response } = await send('GET', '/changes', null, '');
  assert.equal(response.status, 409);
  await send('PUT', '/key', KEY);
  for (const body of [
    {},
    { records: [{ id: 'a b', data: 'x' }] },
    { records: [null] },
    { records: [{ id: 5, data: 'x' }] },
    { records: [{ id: "'; DROP TABLE records", data: 'x' }] },
    { records: [{ id: 'a', data: 'x' }, { id: 'a', data: 'y' }] },
    { records: [{ id: 'a', data: 5 }] },
    { records: Array(201).fill({ id: 'a', data: 'x' }) },
  ]) {
    assert.equal((await send('POST', '/records', body)).status, 400);
  }
  const part = new Uint8Array(1);
  assert.equal((await send('PUT', '/files/a%20b/0', part)).status, 400);
  assert.equal((await send('PUT', '/files/a/x', part)).status, 400);
  assert.equal((await send('PUT', '/files/a/0', new Uint8Array(1_200_000))).status, 400);
  assert.equal((await send('PUT', '/files/a/100', part)).status, 400);
  assert.equal((await send('GET', '/changes?since=-1')).status, 400);
  assert.equal((await send('GET', '/changes?since=x')).status, 400);
  assert.equal((await send('GET', '/other')).status, 404);
});

test('stores only the known fields of the key', async () => {
  const send = open();
  await send('PUT', '/key', { ...KEY, admin: true });
  assert.deepEqual((await json(await send('GET', ''))).key, KEY);
});
