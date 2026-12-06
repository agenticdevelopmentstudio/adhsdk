/** The slug of the client the admin console itself signs in with. Two sources fix it, and a
 *  change to either must change this: the admin site's login page passes `clientId="admin"`
 *  (adhubwebsite `websites/admin.agenticdeveloperhub/app/(auth)/login/page.tsx`, and the same
 *  literal in `app/layout.tsx`, `app/(auth)/auth/callback/page.tsx` and `src/context/auth.tsx`),
 *  and the backend's `clientsFor` defines `admin` as the client "scoped to the admin console alone"
 *  (adhbackend `src/adh/src/auth/oauth/clients.ts`). The operator CLI's client, `adh-admin`, is
 *  a different one and belongs to the hub side.
 *
 *  In a module of its own that imports nothing, published as `./client-slug`: `auth-config.ts`
 *  reads it, and a caller that needs only the slug (the admin site's page test, which holds the
 *  site's `clientId` to it) imports it without pulling in the client's hooks or any pane. */
export const ADMIN_CONSOLE_CLIENT_SLUG = "admin";
