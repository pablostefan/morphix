# Registro de regressões

Use uma entrada por regressão. Registre evidências sanitizadas, sem tokens, dados pessoais ou URLs privadas. Este arquivo começa sem ocorrências documentadas.

## Modelo de entrada

### [Identificador] Resumo

- **Estado:** aberta / corrigida / retestada
- **Área e versão afetadas:**
- **Causa:** condição técnica que permitiu a regressão
- **Prova antes:** passos, resultado observado e evidência sanitizada da falha
- **Correção:** mudança que removeu a causa
- **Prova depois:** mesmos passos e resultado esperado após a correção
- **Prevenção:** teste, validação ou controle adicionado para detectar recorrência
- **Reteste independente:** pessoa diferente da implementação, data, versão e resultado; registre pendências se não foi possível

Não marque como retestada sem a prova depois e o reteste independente. A matriz de validação está em [coverage.md](coverage.md).
