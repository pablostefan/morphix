import { useEffect, useState } from 'react';
import { Accessibility, Box, ChevronDown, CodeXml, Copy, GitBranch, Moon, Search, Sun } from 'lucide-react';
import { useI18n } from './lib/i18n';
import { fetchManifest, fetchA11yReport } from './lib/manifestLoader';
import { a11yPanelModel } from './lib/a11yView';
import { computeFitZoom, useElementSize } from './lib/fitZoom';
import { BrandLogo } from './components/BrandLogo';
import { PreviewFrame } from './components/PreviewFrame';
import { KnobsPanel } from './components/KnobsPanel';
import { A11yPanel } from './components/A11yPanel';
import type {
  A11yReport, BrandPresetOption, FrameLoadInfo, KnobDescriptor, KnobValues,
  ManifestComponent, ManifestStory, MorphixManifest, StageTheme,
} from './types/morphix';

const snapshot = 'morphix-playground-static';

export function Playground() {
  const { t, lang, setLang } = useI18n();
  const [light, setLight] = useState(false);
  const [manifest, setManifest] = useState<MorphixManifest | null>();
  const [report, setReport] = useState<A11yReport | null>(null);
  const [query, setQuery] = useState('');
  const [hash, setHash] = useState(location.hash);
  useEffect(() => {
    document.documentElement.lang = lang === 'pt' ? 'pt-BR' : 'en';
    document.documentElement.dataset.studioTheme = light ? 'light' : 'dark';
  }, [lang, light]);
  useEffect(() => {
    const change = () => setHash(location.hash);
    window.addEventListener('hashchange', change);
    void fetchManifest(snapshot, 'latest').then(data => {
      setManifest(data);
      if (data) void fetchA11yReport(snapshot, data.build?.sha || 'latest').then(setReport);
    });
    return () => window.removeEventListener('hashchange', change);
  }, []);

  const params = new URLSearchParams(hash.slice(1));
  const components = manifest?.components ?? [];
  const selected = components.find(c => c.id === params.get('component')) ?? components.find(c => c.stories[0]?.code) ?? components[0];
  const story = selected?.stories.find(s => s.id === params.get('story')) ?? selected?.stories[0];
  const groups = new Map<string, ManifestComponent[]>();
  for (const c of components) {
    if (![c.title, c.id, c.category, ...(c.tags ?? [])].join(' ').toLowerCase().includes(query.trim().toLowerCase())) continue;
    const category = c.category || t('Components');
    if (!groups.has(category)) groups.set(category, []);
    groups.get(category)!.push(c);
  }
  const build = manifest?.build;
  return <div className="pg">
    <header>
      <BrandLogo size={26} /> <strong>Playground</strong>
      {build && <span className="pg-version"><GitBranch size={14} />{build.branch} {build.shortSha || build.sha?.slice(0, 7)}</span>}
      <button className="pg-button" onClick={() => setLang(lang === 'pt' ? 'en' : 'pt')}>{lang === 'pt' ? 'EN' : 'PT'}</button>
      <button className="pg-button" aria-label={t('Switch interface theme')} onClick={() => setLight(!light)}>
        {light ? <Moon size={16}/> : <Sun size={16}/>}
      </button>
    </header>
    <nav aria-label={t('Components')}>
      <label className="pg-search"><Search size={16}/><input type="search" value={query}
        aria-label={t('Search components')} placeholder={t('Search components')} onChange={e => setQuery(e.target.value)}/></label>
      <div className="pg-list">
        {manifest && !groups.size && <p>{t('No components match.')}</p>}
        {[...groups].map(([category, items]) => <div key={category}>
          <h2>{category}</h2>
          {items.map(c => <a key={c.id} href={'#' + new URLSearchParams({ component: c.id })}
            aria-current={selected === c ? 'page' : undefined}><Box size={15}/>{c.title}</a>)}
        </div>)}
      </div>
    </nav>
    <main key={selected?.id}>
      {!manifest ? <p role="status">{manifest === undefined ? t('Loading…') : t('No published Playground yet.')}</p>
        : !selected ? <p>{t('No components found in the manifest.')}</p>
        : <>
          <h1>{selected.title}</h1>
          {selected.description && <p>{selected.description}</p>}
          {story ? <div className="pg-example">
            <label>{t('Story')}<select value={story.id} onChange={e => {
              location.hash = new URLSearchParams({ component: selected.id, story: e.target.value }).toString();
            }}>{selected.stories.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}</select><ChevronDown size={14}/></label>
            <Example key={story.id} component={selected} story={story} report={report}
              version={build?.sha || build?.shortSha || 'latest'}/>
          </div> : <p>{t('No examples available.')}</p>}
        </>}
    </main>
  </div>;
}

function Example({ component, story, report, version }: {
  component: ManifestComponent; story: ManifestStory; report: A11yReport | null; version: string;
}) {
  const { t, lang } = useI18n();
  const [theme, setTheme] = useState<StageTheme>(story.defaultDark ? 'dark' : 'light');
  const [scale, setScale] = useState(1);
  const [load, setLoad] = useState<FrameLoadInfo>({ status: 'loading' });
  const [retry, setRetry] = useState(0);
  const [knobs, setKnobs] = useState<KnobDescriptor[]>([]);
  const [values, setValues] = useState<KnobValues>({});
  const [brands, setBrands] = useState<BrandPresetOption[]>([]);
  const [brand, setBrand] = useState<string>();
  const [error, setError] = useState('');
  const [copy, setCopy] = useState('');
  const [measure, pane] = useElementSize<HTMLDivElement>();
  const page = component.viewport;
  const model = a11yPanelModel(report, null, component.id, story.id, scale);
  const reading = model?.story === story.id ? model : null;
  const scales = [...new Set([1, 1.5, 2, ...(reading?.scales ?? [])])].sort((a,b) => a-b);
  return <>
    {brands.length > 1 && <label>{t('Brand')}<select value={brand ?? brands[0].id} onChange={e => setBrand(e.target.value)}>
      {brands.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}</select><ChevronDown size={14}/></label>}
    <label>{t('Text scale')}<select value={scale} onChange={e => setScale(Number(e.target.value))}>
      {scales.map(s => <option key={s} value={s}>{s}×</option>)}</select><ChevronDown size={14}/></label>
    <button className="pg-button" aria-pressed={theme === 'dark'} aria-label={t('Toggle component Light / Dark')}
      onClick={() => setTheme(theme === 'light' ? 'dark' : 'light')}>
      {theme === 'light' ? <Sun size={15}/> : <Moon size={15}/>}{t(theme === 'light' ? 'Light' : 'Dark')}
    </button>
    <div className="pg-stage">
      <div className="pg-frame" ref={measure}>
        <PreviewFrame role="catalog" branchSlug={snapshot} version={version} reloadKey={retry}
          isStandaloneDemo={false} restrictTopNavigation componentId={component.id} storyId={story.id}
          stageTheme={theme} textScale={scale} background="surface" zoom={1} brand={brand}
          pageFrame={page && { ...page, scale: computeFitZoom(pane, [], page) }}
          knobValues={values} loadInfo={load} onLoadInfoChange={setLoad} onKnobsDiscovered={setKnobs}
          onBrandsDiscovered={setBrands} onInvalidKnobs={(message, previous) => {
            setError(message); setValues(previous ?? {});
          }} onRetry={() => setRetry(n => n + 1)} />
      </div>
      {knobs.length > 0 && <KnobsPanel knobs={knobs} values={values}
        onChange={(id, value) => { setValues({ ...values, [id]: value }); setError(''); }}
        onReset={() => { setValues({}); setError(''); }}/>}
    </div>
    {error && <p role="alert">{error}</p>}
    <div className="pg-docs">
      <section>
        <h2><CodeXml size={18}/>{t('Implementation')}</h2>
        {component.sourcePaths?.map(path => <code key={path}>{path}</code>)}
        {story.code ? <>
          <p>{t('Initial example. Editing properties only changes the preview.')}</p>
          <pre>{story.code}</pre>
          <button className="pg-button" onClick={async () => {
            try { await navigator.clipboard.writeText(story.code!); setCopy('Code copied'); }
            catch { setCopy('Select and copy the example manually.'); }
          }}><Copy size={14}/>{t('Copy code')}</button> <span role="status">{t(copy)}</span>
        </> : <p>{t('No code example published for this story.')}</p>}
      </section>
      <section>
        <h2><Accessibility size={18}/>{t('Accessibility')}</h2>
        {reading ? <>
          <p>{t('Captured with the original properties at {scale}×.', { scale: reading.scale })}</p>
          <A11yPanel comparing={false} key={lang + reading.scale} model={reading} onChangeScale={setScale}/>
        </> : <p>{t('No accessibility report for this story.')}</p>}
      </section>
    </div>
  </>;
}
