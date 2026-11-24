// Local admin mode.
//
// This fork runs as a single-operator local deployment: there is no account
// system (no Clerk publishable key) and therefore no way to sign in. Without a
// session every account-gated surface — the data-export button, the API Keys
// settings page, premium panels — dead-ends on "Sign in to unlock" with a Sign
// In button that can never succeed.
//
// Local admin mode fixes that coherently in one place: when Clerk is not
// configured, the session reads as a settled, signed-in `admin` user with Pro
// role, and entitlement feature flags report true. Every downstream gate
// (hasPremiumAccess, resolveExportLock, hasFeature, renderApiKeysContent)
// then already sees "signed in + entitled" and serves its content directly.
//
// This is deliberately keyed on "no Clerk configured" rather than on hostname
// or a new env var: a deployment with an account system behaves exactly as
// before, and a deployment without one has no other way to authenticate.

import { isClerkAuthEnabled } from './clerk';
import type { AuthUser } from './auth-state';

/** True when this deployment has no account system, so it runs as local admin. */
export function isLocalAdminMode(): boolean {
  return !isClerkAuthEnabled();
}

/**
 * The synthetic session user for local operation. `role: 'pro'` is what
 * unlocks the premium surfaces (export, API keys, panels) — the operator of a
 * local deployment owns the whole install, so no per-feature grants apply.
 */
export const LOCAL_ADMIN_USER: AuthUser = {
  id: 'local-admin',
  name: 'admin',
  email: 'admin@local',
  role: 'pro',
};
