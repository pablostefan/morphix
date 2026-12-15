const TEAM_SCOPE_PATTERN = /^[a-z0-9][a-z0-9_-]*$/;

export function isValidTeamScope(value: unknown): value is string {
  return typeof value === 'string' && TEAM_SCOPE_PATTERN.test(value);
}

/** Reject the entire directory if any entry is unsafe or the current team is absent. */
export function parseTeamSites(value: unknown, currentScope: unknown): Array<[string, string]> | null {
  if (!isValidTeamScope(currentScope) || !value || typeof value !== 'object' || Array.isArray(value)) return null;
  const entries = Object.entries(value);
  if (!entries.some(([scope]) => scope === currentScope)) return null;
  const seen = new Set<string>();
  for (const [scope, address] of entries) {
    if (!isValidTeamScope(scope) || typeof address !== 'string' || !/^https:\/\/[^/]/i.test(address) || /[\s\\?#]/.test(address) || address.split('/')[2].includes('@')) return null;
    try {
      const url = new URL(address);
      if (url.protocol !== 'https:' || !url.hostname || url.username || url.password) return null;
      const canonical = `${url.origin}${url.pathname.replace(/\/+$/, '')}`;
      if (seen.has(canonical)) return null;
      seen.add(canonical);
    } catch {
      return null;
    }
  }
  return entries as Array<[string, string]>;
}
