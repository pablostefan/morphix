import { useEffect, useState } from 'react';
import { useT } from '../../lib/i18n';
import { fetchRegressionSnapshot, fetchSupportSnapshot } from '../../lib/impactLoader';
import type { RegressionEvidence, SupportIssue, SupportFile } from '../../lib/support';
import type { ImpactIndex } from '../../types/morphix';

export type SupportSource = { issues: SupportIssue[]; regressions: RegressionEvidence[]; local?: boolean } | 'error' | undefined;

export function useSupportSource(index: ImpactIndex | null | undefined, demo: boolean, local?: SupportFile): SupportSource {
  const t = useT();
  const [published, setPublished] = useState<{ index: ImpactIndex; result: SupportSource }>();
  useEffect(() => {
    if (!index || demo || local) return;
    let active = true;
    Promise.allSettled([fetchSupportSnapshot(index.teamScope), fetchRegressionSnapshot(index.teamScope)]).then(([support, regressions]) => {
      if (!active) return;
      setPublished({ index, result: support.status === 'fulfilled'
        ? { issues: support.value, regressions: regressions.status === 'fulfilled' ? regressions.value : [] }
        : 'error' });
    });
    return () => { active = false; };
  }, [index, demo, local]);

  if (local) return { ...local, local: true };
  if (demo) return { issues: [
    { id: '#108', componentId: 'ds_button', scenario: t('Label clipped at large font sizes'), status: 'pending' },
    { id: '#107', componentId: 'ds_badge', scenario: t('Low contrast in dark mode'), status: 'confirmed', fixPr: '41', cutId: 'v1-4-0-rc-2' },
    { id: '#106', componentId: 'ds_badge', scenario: t('Missing label in the warning state'), status: 'confirmed', fixPr: '42' },
    { id: '#105', componentId: 'ds_card', scenario: t('Spacing overridden by the app'), status: 'excluded' },
  ], regressions: [{ issueId: '#106', componentId: 'ds_badge', scenario: t('Missing label in the warning state'), fixPr: '42', testPath: 'test/components/badge_test.dart', baseSha: '1111111111111111111111111111111111111111', headSha: '2222222222222222222222222222222222222222', before: 'failed', after: 'passed' }] };
  return published?.index === index ? published?.result : undefined;
}
