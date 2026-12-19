# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Ressora is a production-tracking dashboard. Users enter a daily **plan** and one or more **fact** reports giving quantities per manufacturing operation, and view plan vs. fact as Chart.js line charts. It is a Svelte 3 SPA (Rollup) with Vercel serverless functions in `api/` backed by MongoDB (Mongoose). UI text and API error messages are in Russian.

## Commands

- `npm run dev`: Rollup watch build into `public/build/`, served by `sirv` on localhost:8080 with livereload. This serves **only the frontend**. The `/api/*` routes are Vercel functions and need the Vercel runtime (e.g. `vercel dev`) to run locally.
- `npm run build`: production (minified) bundle.
- `npm start`: serve `public/` statically.

- `npm run check`: the common check, run locally and by `.github/workflows/check.yml`. It currently runs `npm run lint:workflows`, which is jactionlint 2.7.2 on `.github/workflows/` (`scripts/jactionlint.sh` downloads the pinned release, verifies its sha256 and caches it in `.cache/`). Extra arguments go to jactionlint, e.g. `npm run lint:workflows -- --profile pedantic`.

There are no tests or TypeScript. `scripts/setupTypeScript.js` is unused, left over from the Svelte template.

## CI and workflows

- `.github/workflows/claude.yml` answers `/claude ...` comments on issues and PRs with `anthropics/claude-code-action` (model `claude-sonnet-5-5`, secret `CLAUDE_CODE_OAUTH_TOKEN` from `claude setup-token`). The Claude Code CLI version is pinned in `.github/claude-code/package-lock.json`. Keep it in step with the version the pinned action release is built for.
- The Claude job has `contents: write` and can edit and push. On an issue it pushes to a new `claude/` branch, and on an open PR to that PR's branch. It never pushes to `main` and does not open PRs itself. Its Bash is limited to the action's git wrappers (`--permission-mode acceptEdits`), so it cannot run `npm` or other commands, and `GITHUB_TOKEN` cannot push changes to `.github/workflows/`.
- Every `uses:` is pinned to a full commit SHA with the version in a trailing comment. Keep this pattern when you add or bump actions.
- `.github/jactionlint.yaml` holds the linter config. Its `ignores` entries need a `reason` and an `expires` date. The only one accepts `dangerous-triggers` for `claude.yml`, whose `issue_comment` trigger is required.

Environment variables (backend): `MONGO_URI`, `JWT_SECRET`.

## Backend architecture (`api/`)

- Every non-underscore file in `api/` is a Vercel route (`signin`, `logout`, `user`, `summary`). Underscore folders (`_controllers`, `_models`, `_utils`, `_errors`) are shared modules and are not routes.
- **One endpoint per resource, dispatched by request body.** The route handlers branch on `req.body.method` (summary) or on body shape and HTTP method (user: `DELETE` deletes; null body lists all users; `{getCurrentUser: true}` returns the current user; a body with `name` creates a user). Most calls are `POST`. When adding an operation, add a `method` value on the client and a branch in the route file.
- Route handlers `JSON.stringify(req.body)` before calling a controller, and controllers `JSON.parse` it again. Keep this round-trip consistent when adding handlers.
- Auth: `signin` sets an httpOnly `jwt` cookie, and `_utils/authentication.js#auth` verifies it and returns the payload (`{_id}`) or `{authMessage}`. Note that `signin` signs with a hardcoded `'dev-secret'`, while `auth` verifies with `JWT_SECRET` (default `'dev-secret'`). Setting `JWT_SECRET` without changing signin breaks auth.
- `_utils/db.js` connects Mongoose when it is imported, and the models import it from there.
- **Chart data is built on the server.** `_utils/create-chart-data.js` (one summary) and `_utils/create-total-chart-data.js` (a range of more than 2 summaries, aggregated) return `{labels, datasets: [{data}, {data}?], date}`. `datasets[0]` is plan and `datasets[1]` is fact, where all fact entries are summed per operation `brief`. Labels and data are padded with `''`/`NaN` at both ends so the line chart has margins.

## Data model

- `Summary`: one per `date` (unique string). `plan` is a single `{created_by, operation_list}` and `fact` is an **array** of those, because each fact submission appends an entry. `operation_list` items are `{title, brief, quantity}`.
- The canonical list of operations (Russian `title` plus English `brief` key) is in `src/data.js`. Aggregation keys on `brief` and relies on the order being consistent across plan and fact.
- `User`: `login`, `name` (both unique), `password` (bcrypt, `select: false`), `admin`.

## Frontend architecture (`src/`)

- `App.svelte` is the controller. Pages (`src/pages/*`) do not call the API: they `dispatch('routeEvent', {method, ...})`, and `App.svelte#routeEventHandler` makes the call through `apiCalls.js` and updates the stores. Follow this pattern when adding features.
- Routing uses `svelte-spa-router` with hash routes `/signin`, `/signup`, `/users` and `/data`.
- Global state is in `stores.js` (`currentUser`, `currentSummary`, `previousSummary`, `chartData`, `isPending`, ...). `components/chart/Chart.svelte` renders whatever is in the `chartData` store and rebuilds the Chart.js instance on every update, so to change the chart, set `chartData`.
- Server chart data gets colors and labels in `helpers/add-styles-chart.js`, using `components/chart/chartStyles.js`. The data-entry modal previews its input locally with `helpers/fill-chart-with-input-data.js`.
- Entering data: if `currentSummary` is dated today, the modal input is appended as a new `fact` entry (`updateSummary`). Otherwise it creates a new summary with the input as `plan` (`createSummary`).
- Login persistence: a `localStorage` flag `ressoraLoggedIn` sits on top of the httpOnly cookie.
- Error messages exist twice: `api/_errors/messages-constants.js` (server) and `src/errors/messages-constants.js` (client, mapped from HTTP status in `errors/error-handler.js`).
- `src/chart/` is dead code (it references undefined globals and is not imported).
