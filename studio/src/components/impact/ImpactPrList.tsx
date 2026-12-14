import { Search } from 'lucide-react';
import { useT } from '../../lib/i18n';
import type { ImpactPrIndexEntry } from '../../types/morphix';

interface Props {
  prs: ImpactPrIndexEntry[];
  selected?: string;
  query: string;
  filter: string;
  onQuery: (value: string) => void;
  onFilter: (value: string) => void;
  onSelectPr: (number: string) => void;
}

export function ImpactPrList({
  prs,
  selected,
  query,
  filter,
  onQuery,
  onFilter,
  onSelectPr,
}: Props) {
  const t = useT();
  const label = t('Title, component or #PR');
  return (
    <aside className="impact-list" aria-label={t('Changes')}>
      <label className="impact-search-wrap">
        <Search size={14} />
        <input
          type="search"
          className="impact-search-input"
          aria-label={label}
          placeholder={label}
          value={query}
          onChange={(event) => onQuery(event.target.value)}
        />
      </label>
      <div className="impact-chip-group">
        {[
          ['all', 'All states'],
          ['open', 'Open'],
          ['merged', 'Merged'],
          ['closed', 'Closed'],
        ].map(([value, name]) => (
          <button
            key={value}
            className="impact-chip"
            aria-pressed={filter === value}
            onClick={() => onFilter(value)}
          >
            {t(name)}
          </button>
        ))}
      </div>
      <div className="impact-entries">
        {prs.map((pr) => (
          <button
            key={pr.number}
            aria-current={selected === pr.number ? 'page' : undefined}
            onClick={() => onSelectPr(pr.number)}
          >
            {pr.title || pr.branch}
            <small>
              #{pr.number} ·{' '}
              {t(
                pr.state === 'open'
                  ? 'Open change'
                  : pr.state === 'merged'
                    ? 'Merged PR'
                    : 'Closed PR',
              )}
            </small>
          </button>
        ))}
        {!prs.length && (
          <p role="status">
            {t(
              query || filter !== 'all'
                ? 'No pull requests match these filters.'
                : 'No pull requests recorded yet.',
            )}
          </p>
        )}
      </div>
    </aside>
  );
}
