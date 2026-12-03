import { strToU8, zipSync } from 'npm:fflate@0.8.2';
import { type Answer, type GetClaims, isUuid, signedInUser } from '../_shared/auth.ts';
import { json, readOptionalJsonObject } from '../_shared/http.ts';

export type Row = Record<string, unknown>;

/** `sync_pull`'s answer: every synced table under `changes`, personal data decrypted. */
export interface Pull {
  changes: Record<string, Row[]>;
}

export interface ExportDeps {
  getClaims: GetClaims;
  /** `sync_pull(null)` as the user whose access token this is. */
  pull: (token: string) => Promise<Answer<Pull>>;
  now?: () => Date;
  log?: (message: string) => void;
}

/**
 * `POST` with the user's access token (docs/TRD.md, "Account export and
 * deletion"). No body, or `{}`, exports the whole account; `{"client_id":
 * "<uuid>"}` exports one client and their rows, to answer that client's access
 * request. Answers a ZIP with `<table>.json` and `<table>.csv` per table.
 *
 * The data comes from `sync_pull(null)` run as the caller, so RLS keeps it to
 * their rows and the decryption is the sync's own. Soft-deleted rows are in
 * it: they are data we still hold.
 */
export function createExportHandler(deps: ExportDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.error;
  const now = deps.now ?? (() => new Date());

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    try {
      const user = await signedInUser(request, deps.getClaims);
      if (user === null) return json({ error: 'unauthorized' }, 401);

      const body = await readOptionalJsonObject(request);
      const clientId = body?.client_id;
      if (body === null || (clientId !== undefined && !isUuid(clientId))) {
        return json({ error: 'invalid_request' }, 400);
      }

      const { data, error } = await deps.pull(user.token);
      if (error || !data) throw new Error(`sync_pull: ${error?.message ?? 'no data'}`);

      const tables = clientId === undefined ? data.changes : forClient(data.changes, clientId.toLowerCase());
      if (tables === null) return json({ error: 'not_found' }, 404);

      const date = now().toISOString().slice(0, 10);
      return new Response(zip(tables), {
        headers: {
          // The Supabase clients (Dart and JS) hand back bytes only for octet-stream;
          // application/zip would be decoded as text. The name says it is a ZIP.
          'content-type': 'application/octet-stream',
          'content-disposition': `attachment; filename="rewizyta-${date}.zip"`,
          'cache-control': 'no-store',
        },
      });
    } catch (error) {
      log(`export-account: ${error instanceof Error ? error.message : error}`);
      return json({ error: 'server_error' }, 500);
    }
  };
}

/**
 * One client's rows: the client, and the equipment, appointments, visits and
 * reminders that name it, and the visit items of those visits. Null when the
 * client is not among the caller's rows.
 */
export function forClient(tables: Record<string, Row[]>, clientId: string): Record<string, Row[]> | null {
  const clients = (tables.clients ?? []).filter((row) => row.id === clientId);
  if (clients.length === 0) return null;
  const ofClient = (table: string) => (tables[table] ?? []).filter((row) => row.client_id === clientId);
  const visits = ofClient('visits');
  const visitIds = new Set(visits.map((row) => row.id));
  return {
    clients,
    equipment: ofClient('equipment'),
    appointments: ofClient('appointments'),
    visits,
    visit_items: (tables.visit_items ?? []).filter((row) => visitIds.has(row.visit_id)),
    reminders: ofClient('reminders'),
  };
}

function zip(tables: Record<string, Row[]>): Uint8Array<ArrayBuffer> {
  const files: Record<string, Uint8Array> = {};
  for (const [table, rows] of Object.entries(tables)) {
    files[`${table}.json`] = strToU8(JSON.stringify(rows, null, 2));
    files[`${table}.csv`] = strToU8(toCsv(rows));
  }
  return zipSync(files) as Uint8Array<ArrayBuffer>;
}

/**
 * RFC 4180, CRLF, with a byte-order mark so a spreadsheet reads the Polish
 * letters as UTF-8. The columns are the first row's keys (every row of a table
 * has the same ones); an empty table is an empty file. Lists and objects are
 * written as JSON, null as an empty cell. No formula escaping: every value was
 * typed by the technician or rendered from their template, and a `'` before a
 * `+` would rewrite every phone number. The JSON files are the exact data.
 */
export function toCsv(rows: Row[]): string {
  if (rows.length === 0) return '';
  const columns = Object.keys(rows[0]);
  const lines = [columns, ...rows.map((row) => columns.map((column) => row[column]))];
  return '\uFEFF' + lines.map((cells) => cells.map(csvCell).join(',') + '\r\n').join('');
}

function csvCell(value: unknown): string {
  if (value === null || value === undefined) return '';
  const text = typeof value === 'object' ? JSON.stringify(value) : String(value);
  return /[",\r\n]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
}
