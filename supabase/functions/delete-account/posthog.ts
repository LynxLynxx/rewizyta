// Deletes a deleted account's analytics person and events at PostHog (docs/TRD.md, "Account export and deletion").
import type { Env } from '../_shared/email/create_email_gateway.ts';

/** PostHog's EU cloud; a self-hosted PostHog or the US region is not supported. */
const posthogHost = 'https://eu.posthog.com';
const posthogTimeoutMs = 10_000;

/** Null when this project has no PostHog key. */
export function createAnalyticsEraser(
  env: Env,
  log: (message: string) => void,
  fetchFn: typeof fetch = fetch,
): ((userId: string) => Promise<void>) | null {
  // A personal API key with the scope `person:write` only, not the project key that ships in the app.
  const key = env('POSTHOG_PERSONAL_API_KEY')?.trim();
  const project = env('POSTHOG_PROJECT_ID')?.trim();
  if (!key && !project) return null;
  if (!key || !project) {
    const missing = key ? 'POSTHOG_PROJECT_ID' : 'POSTHOG_PERSONAL_API_KEY';
    log(`delete-account: no PostHog delete: ${missing} is not set`);
    return null;
  }
  const url = `${posthogHost}/api/projects/${encodeURIComponent(project)}/persons/bulk_delete/`;

  // Every message is fixed: the caught error and PostHog's answer may hold the key or personal data.
  return async (userId) => {
    let response: Response;
    try {
      response = await fetchFn(url, {
        method: 'POST',
        headers: { 'authorization': `Bearer ${key}`, 'content-type': 'application/json' },
        body: JSON.stringify({ distinct_ids: [userId], delete_events: true }),
        // The key goes to this host only.
        redirect: 'error',
        signal: AbortSignal.timeout(posthogTimeoutMs),
      });
    } catch {
      throw new Error('posthog: request failed');
    }
    if (response.status !== 202) {
      await response.body?.cancel().catch(() => {});
      throw new Error('posthog: deletion not accepted');
    }
    const body = await response.json().catch(() => null);
    if (typeof body !== 'object' || body === null || Array.isArray(body)) {
      throw new Error('posthog: unreadable answer');
    }
    const errors = body.deletion_errors ?? [];
    if (!Array.isArray(errors) || errors.length > 0) throw new Error('posthog: deletion failed');
  };
}
