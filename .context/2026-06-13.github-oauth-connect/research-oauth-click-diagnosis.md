---
status: completed
date: 2026-06-13
subject: 2026-06-13.github-oauth-connect
topics:
  - github-oauth
  - omniauth
  - turbo
  - cors
related:
  - plan-github-oauth-connect-phases.md
  - plan-github-oauth-connect.md
informs:
  - plan-github-oauth-connect-phases.md
---

# OAuth click diagnosis

## Problem

On `/repositories`, clicking `Sign in with GitHub` appears to do nothing.

## What the server actually does

`POST /auth/github` succeeds in the OmniAuth middleware and returns a redirect.

Evidence from a local reproduction with a Rails integration session using host `localhost`:

- `GET /repositories` => `200`
- form method => `post`
- CSRF token present => `true`
- `POST /auth/github` => `302`
- `Location` => `https://github.com/login/oauth/authorize?...redirect_uri=http%3A%2F%2Flocalhost%3A3000%2Fauth%2Fgithub%2Fcallback...`

OmniAuth debug output during the request:

- `(github) Setup endpoint detected, running now.`
- `(github) Request phase initiated.`

This rules out:

- missing `/auth/github` route
- missing credentials
- request-phase crash before redirect
- CSRF rejection in the request phase

## Browser reproduction

Using a real browser against `http://localhost:3000/repositories`:

- clicking the sign-in button keeps the page on `/repositories`
- network shows `POST http://localhost:3000/auth/github` => `302`
- the redirect target is GitHub OAuth authorize URL
- the browser console shows:

```text
Access to fetch at 'https://github.com/login/oauth/authorize?...' (redirected from 'http://localhost:3000/auth/github') from origin 'http://localhost:3000' has been blocked by CORS policy
Failed to load resource: net::ERR_FAILED
TypeError: Failed to fetch
```

## Root cause

The sign-in control is rendered with `button_to` inside a Turbo-enabled layout:

```erb
<%= button_to "Sign in with GitHub", "/auth/github",
              method: :post, class: "sign-in" %>
```

`app/javascript/application.js` imports `@hotwired/turbo-rails`, so Turbo intercepts the form submit and sends it with `fetch`.

That is wrong for cross-origin OAuth request-phase redirects. The OAuth start endpoint must trigger a normal browser navigation, not a Turbo/XHR fetch. When Turbo follows the `302` via `fetch`, the cross-origin redirect to `https://github.com/login/oauth/authorize?...` is blocked by CORS, so the visible page never leaves `/repositories`.

## Conclusion

The OAuth stack is working. The bug is in the client-side submission mode of the sign-in form. The sign-in form must opt out of Turbo (`data-turbo="false"` / `form: { data: { turbo: false } }`) so the browser performs a full-page navigation to GitHub.

## Notes

- The temporary debug instrumentation in `config/initializers/omniauth.rb` produced useful signal but is diagnostic-only and should be reverted after the fix.
- The unrelated `/service-worker.js` routing error is noise.
