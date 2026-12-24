# <Project name> threat model

What we protect, from whom, and which risks we accept. Zeview's reviewer checks every reviewed PR against this file, so keep it under a page. Never put secrets, internal hostnames or unfixed weaknesses here.

## Where it runs and who can reach it

- <Home network only, behind a VPN | public internet, sign-up open to anyone>

## What we protect

- <User passwords and sessions>

## Who we defend against

- <Anyone on the internet without an account>
- <A signed-in user trying to read another user's data>

## Must

Breaking one of these is a critical finding.

- <Every route under /api checks the session, except /api/health>

## Prefer

Going against one of these is a warning.

- <Validate input where it enters the system, with the schemas in `src/schemas/`>

## Accepted risks

The reviewer doesn't report these unless a change makes one worse.

- <No rate limit on the local dev server: it never leaves the machine>
