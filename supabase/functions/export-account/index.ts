// export-account: the user's data as a ZIP, called by the app with the user's session (see handler.ts).
import { createUserClient } from '../_shared/supabase_admin.ts';
import { createExportHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);

Deno.serve(createExportHandler({
  getClaims: (token) => createUserClient(env, token).auth.getClaims(token),
  pull: async (token) => await createUserClient(env, token).rpc('sync_pull', { since: null }),
}));
