import type { CodeBinding, KnobValue, KnobValues, ManifestStory } from '../types/morphix';

function dartLiteral(kind: CodeBinding['kind'], value: KnobValue) {
  switch (kind) {
    case 'string':
      if (typeof value === 'string') {
        const text = JSON.stringify(value).slice(1, -1).replace(/['$]/g, '\\$&');
        return "'" + text + "'";
      }
      break;
    case 'enumeration':
      if (typeof value === 'string' && /^[a-zA-Z$][\w$]*$/.test(value)) return value;
      break;
    case 'integer':
      if (typeof value === 'number' && Number.isFinite(value)) {
        return String(Math.sign(value) * Math.round(Math.abs(value)));
      }
      break;
    case 'decimal':
      if (Number.isFinite(value)) return String(value);
      break;
    case 'boolean':
      if (typeof value === 'boolean') return String(value);
      break;
    case 'callback0':
    case 'callback1':
      if (typeof value === 'boolean') return value ? (kind === 'callback0' ? '() {}' : '(_) {}') : 'null';
  }
}

export function playgroundCode({ code, codeBindings }: ManifestStory, values: KnobValues) {
  const pending = new Set(Object.keys(values));
  if (!code || !pending.size) return code;
  if (!Array.isArray(codeBindings)) return;
  // Offsets refer to the original Dart call, even when an edit changes its length.
  let result = '';
  let cursor = 0;
  for (const binding of codeBindings) {
    if (!binding || !pending.delete(binding.id)) continue;
    const { start, end, kind, id } = binding;
    if (!Number.isInteger(start) || !Number.isInteger(end) ||
        start < cursor || end <= start || end > code.length) return;
    const literal = dartLiteral(kind, values[id]);
    if (literal === undefined) return;
    result += code.slice(cursor, start) + literal;
    cursor = end;
  }
  if (!pending.size) return result + code.slice(cursor);
}
