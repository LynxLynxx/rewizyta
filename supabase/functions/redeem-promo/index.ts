// redeem-promo: pays a waitlist promo code out to the caller, called by the app with the user's session (see handler.ts).
import { createAdminClient, createUserClient } from '../_shared/supabase_admin.ts';
import { createRedeemHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);
const admin = createAdminClient(env);

Deno.serve(createRedeemHandler({
  getClaims: (token) => createUserClient(env, token).auth.getClaims(token),
  redeem: async (userId, code) => await admin.rpc('redeem_promo', { p_user_id: userId, p_code: code }),
}));
