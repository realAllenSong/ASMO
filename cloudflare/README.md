# Cloudflare

The site in `docs/` is also served from Cloudflare, on the Worker `asmo`
(static assets, plus `worker.js` for byte ranges on the demo video), at asmo.entropinia.com. GitHub
Pages still publishes `docs/` from `main` and stays as the fallback.

- `stage.sh` copies `docs/` into `.cf-site/` as Pages serves it, plus `_headers`.
- `wrangler.jsonc`: `auto-trailing-slash` serves `guides/x/index.html` at
  `/guides/x/` like Pages; unknown paths get a plain 404. Static assets ignore
  `Range`, so `.mp4` requests go to `worker.js` first, which answers with 206
  like Pages; Safari needs that to play video.
- `.github/workflows/cloudflare.yml` deploys on every push to `main` that
  touches `docs/` or `cloudflare/`. It needs the repo secret
  `CLOUDFLARE_API_TOKEN` (account token, Workers Scripts: Edit).

Local preview: `cloudflare/stage.sh && npx wrangler@4 dev --config cloudflare/wrangler.jsonc`.
