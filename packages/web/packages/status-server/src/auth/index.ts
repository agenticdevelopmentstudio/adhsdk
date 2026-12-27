export { createDefaultAuthGate } from './default-adapter';
export type { AuthGate, AuthRequest, AuthResolution, AuthVars, Tier } from './port';
export { resolveUserSession, isSignedIn, type UserSession } from './session';
