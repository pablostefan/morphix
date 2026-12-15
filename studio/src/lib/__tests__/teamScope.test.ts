import { describe, expect, it } from 'vitest';
import { isValidTeamScope, parseTeamSites } from '../teamScope';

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


describe('parseTeamSites', () => {
  it('accepts a directory containing the current team', () => {
    const sites = { design: 'https://studio.example/design/', checkout: 'https://other.example/' };
    expect(parseTeamSites(sites, 'design')).toEqual(Object.entries(sites));
  });
  it('rejects absent scopes and unsafe or malformed directories', () => {
    for (const value of [null, [], {}, { other: 'https://example.com' },
      { design: 'http://example.com' }, { design: 'https:example.com' },
      { design: 'https://@example.com' }, { design: 'https://user:pass@example.com' },
      { design: 'https://example.com/?token=secret' }, { design: 'https://example.com/#review' },
      { design: 'https://example.com/?' }, { design: 'javascript:alert(1)' },
      { design: 'https://example.com', checkout: 'https://example.com/' },
      { design: 'https://example.com', 'Bad Scope': 'https://example.com' }, { design: 42 }]) {
      expect(parseTeamSites(value, 'design')).toBeNull();
    }
  });
});
