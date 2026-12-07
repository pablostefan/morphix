# Morphix Studio

Web UI (React + TypeScript + Vite) for comparing Flutter Design System previews side-by-side in Pull Requests and browsing component catalogs.

## Development

```bash
npm install
npm run dev
```

When run standalone without mounted Flutter Web builds, Studio starts in interactive `Demo local` mode.

## Production Build

```bash
npm run lint
npx tsc --noEmit
npm run build
```

Built assets use relative `./assets/...` paths so the static bundle runs cleanly at any GitHub Pages repository subpath.
