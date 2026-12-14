import { describe, expect, it } from 'vitest';
import { isValidTeamScope } from '../teamScope';

describe('isValidTeamScope', () => {
  it('accepts lowercase slugs beginning with a letter or digit', () => {
    expect(isValidTeamScope('design-system')).toBe(true);
    expect(isValidTeamScope('2d_ui_team')).toBe(true);
    expect(isValidTeamScope('a')).toBe(true);
  });

  it('rejects missing, malformed, or non-string values', () => {
    for (const value of [undefined, null, '', '-team', '_team', 'Team', 'team scope', 'team.scope', 42]) {
      expect(isValidTeamScope(value)).toBe(false);
    }
  });
});
