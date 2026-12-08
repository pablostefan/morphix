# morphix_design_system

Design system de exemplo usado para testar o Morphix neste repositório (dogfooding): os widgets têm `@Morphix` na classe, o `morphix.yaml` da raiz aponta para cá (`package_dir: morphix_design_system`) e o catálogo é gerado em `.dart_tool/morphix/catalog` pelo `dart run morphix generate`, `serve` ou `ci`.

## Widgets

- `DsButton`: botão com `DsButtonVariant.primary`, `secondary` e `danger`, estado desabilitado e `isLoading`.
- `DsBadge`: selo com `DsBadgeTone.neutral`, `success`, `warning` e `error`.
