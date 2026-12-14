const TEAM_SCOPE_PATTERN = /^[a-z0-9][a-z0-9_-]*$/;

export function isValidTeamScope(value: unknown): value is string {
  return typeof value === 'string' && TEAM_SCOPE_PATTERN.test(value);
}
