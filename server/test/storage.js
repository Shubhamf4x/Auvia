import { DatabaseSync } from 'node:sqlite';

export function storage() {
  const database = new DatabaseSync(':memory:');
  return {
    sql: {
      exec(query, ...values) {
        const rows = database.prepare(query).all(...values);
        return { toArray: () => rows, [Symbol.iterator]: () => rows.values() };
      },
    },
    transactionSync(work) {
      database.exec('BEGIN');
      try {
        work();
        database.exec('COMMIT');
      } catch (error) {
        database.exec('ROLLBACK');
        throw error;
      }
    },
  };
}
