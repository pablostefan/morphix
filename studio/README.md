# Morphix Studio

Web UI (React + TypeScript + Vite) that compares the Base and Head previews of a Flutter design system on pull requests and browses the component catalog.

## Development

```bash
npm ci
npm run dev
```

Without published previews next to it, the Studio opens in **Demo** mode with sample data.

## Checks and build

```bash
npm run lint
npm test
npm run build   # tsc -b + vite build
```

Built assets use relative `./assets/...` paths, so the bundle works under any subpath (GitHub Pages, a bucket prefix). `dart run morphix ci` builds it from this folder, from a release asset or from a clone of the repository.
