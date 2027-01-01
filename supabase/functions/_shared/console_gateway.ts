/**
 * The console gateways print what they are given, so they start only outside a
 * hosted project: locally and on a self-hosted server.
 */
export function refuseConsoleOnHosted(env: (name: string) => string | undefined, setting: string): void {
  const url = URL.parse(env('SUPABASE_URL')?.trim() ?? '');
  if (url?.protocol === 'https:' && url.hostname.endsWith('.supabase.co')) {
    throw new Error(`${setting}=console does not run on a hosted project`);
  }
}
