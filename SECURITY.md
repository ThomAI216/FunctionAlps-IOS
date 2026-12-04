# Security

## Reporting a vulnerability

Please do not open a public issue. Write to the contact address published on functionalps.ch with what you found and how to reproduce it. We acknowledge within three working days and ask that you do not disclose it before a fix is agreed.

## Rules for contributors and coding agents

This repository is public. Treat everything committed here as published.

1. **No secrets.** The app holds only the publishable key. No `.p8`, `.p12`, provisioning profiles, service keys or tokens, in any file or in history.
2. **No real personal data**, anywhere: not in migrations, seeds, fixtures, tests, docs or commit messages. No real names, emails, ids or health details. Use synthetic values.
3. **No details of an unresolved vulnerability** in code comments, docs, issues or commit messages.
4. **Every edge function authenticates its caller in code** (verify the user from the token; shared secrets are compared in constant time and the function refuses when the secret is unset). A function that runs without JWT verification needs a written reason. The helpers are `supabase/functions/_shared/auth.ts` (signed-in user, bounded request body) and `_shared/shared-secret.ts` (server-to-server header).
5. **Identity comes from the verified token**, never from the request body or from user-editable metadata.
6. **Never pass a request body straight into a database write.** Allow-list the fields.
7. **Caps on every input** that costs money or storage (body size, text length, file size), and only expected hosts for any URL the server fetches.
8. **Tokens stay in the Keychain**; nothing sensitive in UserDefaults or logs.
9. **Workflows:** actions pinned by commit, least-privilege `permissions`, inputs passed through environment variables, deploys behind an approval.
10. A function retired in this repo must also be retired where it is deployed.

Internal security documentation is kept in a private repository.
