// delete-account: deletes the caller's account, called by the app after a fresh password sign-in (see handler.ts).
import { createAdminClient, createUserClient } from '../_shared/supabase_admin.ts';
import { createDeleteHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);
const admin = createAdminClient(env);

Deno.serve(createDeleteHandler({
  getClaims: (token) => createUserClient(env, token).auth.getClaims(token),
  deleteAccountData: async (userId, reason) =>
    await admin.rpc('delete_account', { p_user_id: userId, p_reason: reason }),
  deleteAuthUser: (userId) => admin.auth.admin.deleteUser(userId),
}));
