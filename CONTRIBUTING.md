# Contributing

Each folder is an independent project; see its README for setup.

## Checks to run before opening a pull request

| Project | Commands |
|---|---|
| `server/` | `npm ci`, `npm run build`, `npm test` (tests need PostgreSQL and `DATABASE_URL`, `JWT_SECRET`) |
| `dashboard/` | `npm ci`, `npm run lint`, `npm run build` |
| `landing-page/` | `npm ci`, `npm run lint`, `npm run build` |
| `mobile/` | `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test` |

## Guidelines

- Keep pull requests focused, and add a test for any bug you fix.
- Never commit secrets, `.env` files, keystores or `google-services.json`.
- Describe user-visible or privacy-relevant changes in the pull request.
