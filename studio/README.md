# Morphix Studio

Web UI (React + TypeScript + Vite) that compares the Base and Head previews of a Flutter design system on pull requests and browses the component catalog.

## Development

```bash
npm ci
npm run dev
```

Without published previews next to it, the Studio opens in **Demo** mode with sample data.

## Graph page

Open with `?view=graph` (or the **Graph** tab, shortcut `G`); `&component=<id>` or `&symbol=<Name>` focuses a node. Data comes from `morphix-graph/graph.json` of the chosen preview. Columns run tokens → theme → widgets → stories; clicking a node highlights its dependents and dependencies. Propagation stops at the global theme unless **Through theme** is on. Dashed edges are uncertain. The side panel shows cycles, most used tokens and unused tokens. If the preview has no graph, the page says so. Details: [docs/ci.md](../docs/ci.md#página-graph-no-studio).

## Checks and build

```bash
npm run lint
npm test
npm run build   # tsc -b + vite build
```

Built assets use relative `./assets/...` paths, so the bundle works under any subpath (GitHub Pages, a bucket prefix). `dart run morphix ci` builds it from this folder, from a release asset or from a clone of the repository.
