# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub's
["Report a vulnerability"](../../security/advisories/new) form on this
repository's Security tab. Do not open a public issue for security problems.

Include the affected component (`server/`, `mobile/`, `dashboard/`,
`landing-page/` or `otp-service/`), steps to reproduce, and the impact you
expect. We aim to acknowledge reports within a week.

## Scope notes

- Sanchara handles trip and location data collected with the traveller's
  consent, so privacy issues (leaking location data, access to another
  account's data) are treated as security issues.
- Never commit real secrets. Use the `.env.example` files as templates.
