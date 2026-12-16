import { buildEmbedUrl } from './lib/iframeBridge';
import { GalleryPreview, GalleryRuntime } from './components/GalleryPreview';
import { PlaygroundRequest, RequestMark } from './components/PlaygroundRequest';
import { CaptureMark } from './components/ReviewCaptureMark';
import { readMark, readProps } from './lib/playgroundRequest';
import { playgroundCode } from './lib/playgroundCode';
import { useEffect, useRef, useState } from 'react';
import { LayoutGrid, Pause, Play, X, MessageCirclePlus, AudioLines, Box, ChevronDown, ChevronRight, Layers, SlidersHorizontal, Workflow, CodeXml, Copy, GitBranch, Maximize2, Menu, Minimize2, Moon, Search, Smartphone, Sun } from 'lucide-react';
import { useI18n } from './lib/i18n';
import { fetchManifest, fetchA11yReport } from './lib/manifestLoader';
import { a11yPanelModel } from './lib/a11yView';
import { useElementSize } from './lib/fitZoom';
import { InspectorTabs } from './components/InspectorTabs';
import { PlaygroundChoice } from './components/PlaygroundChoice';
import { BrandLogo } from './components/BrandLogo';
import { PreviewFrame } from './components/PreviewFrame';
import { KnobsPanel } from './components/KnobsPanel';
import { A11yPanel } from './components/A11yPanel';
import type {
  A11yReport, BrandPresetOption, FrameLoadInfo, KnobDescriptor, KnobValues,
  ManifestComponent, ManifestStory, MorphixManifest, StageTheme,
} from './types/morphix';

const snapshot = 'morphix-playground-static';

const tokenLabels = new Map([
  ['color', 'Colors'], ['spacing', 'Spacing'], ['radius', 'Corner radius'], ['duration', 'Duration'],
]);

const groups = [
  { name: 'Foundations', icon: Layers },
  { name: 'Components', icon: Box },
  { name: 'Pages', icon: Smartphone },
  { name: 'Flows', icon: Workflow },
] as const;

function groupName(c: ManifestComponent) {
  if (c.tags?.includes('morphix:flow')) return 'Flows';
  if (c.kind === 'page' || c.viewport) return 'Pages';
  return 'Components';
}

function tokenColor(value: string) {
  return '#' + value.slice(4) + value.slice(2, 4);
}

function TokenPreview({ entries }: { entries: NonNullable<MorphixManifest['tokens']> }) {
  return <span className="pg-token-preview" aria-hidden="true">
    {entries.slice(0, 5).map(({ ref, category, value }) => <span key={ref}>
      {category === 'color' ? <i style={{ backgroundColor: tokenColor(value) }}/> : <>
        {category === 'spacing' && <i style={{ height: Math.min(80, Number(value)), width: 18 }}/>}
        {category === 'radius' && <i style={{ borderRadius: Number(value) }}/>}
        {value}
      </>}
    </span>)}
  </span>;
}

function normalize(value: string) {
  return value.normalize('NFD').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
}

export function Playground() {
  const { t, lang, setLang } = useI18n();
  const [light, setLight] = useState(false);
  const [manifest, setManifest] = useState<MorphixManifest | null>();
  const [report, setReport] = useState<A11yReport | null>(null);
  const [showNav, setShowNav] = useState(false);
  const [query, setQuery] = useState('');
  const [paused, setPaused] = useState(() => matchMedia('(prefers-reduced-motion: reduce)').matches);
  const galleryScroll = useRef(0);
  const [closed, setClosed] = useState<string[]>([]);
  const [searchClosed, setSearchClosed] = useState<string[]>([]);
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
  const selected = components.find(c => c.id === params.get('component'));
  const story = selected?.stories.find(s => s.id === params.get('story')) ?? selected?.stories[0];
  const tokens = manifest?.tokens ?? [];
  const showTokens = tokens.length > 0 && params.get('view') === 'tokens';
  const gallery = !selected && !showTokens;
  const search = normalize(query);
  const searchLabel = t(gallery ? 'Search by code or Figma name' : 'Search catalog');
  const searchField = <label className="pg-search"><Search size={16}/><input type="search" name="components" autoComplete="off" value={query}
    aria-label={searchLabel} placeholder={searchLabel} onChange={e => { setQuery(e.target.value); setSearchClosed([]); galleryScroll.current = 0; }}/></label>;
  const categories = [...new Set([...tokenLabels.keys(), ...tokens.map(token => token.category)])]
    .map(id => ({
      id,
      label: t(tokenLabels.get(id) ?? id),
      entries: tokens.filter(token => token.category === id),
    })).filter(category => category.entries.length);
  const selectedCategory = categories.find(category => category.id === params.get('category'));
  const matches = categories.filter(({ id, label, entries }) =>
    [t('Foundations'), t('Tokens'), id, label, ...entries.map(token => token.ref)]
      .some(name => normalize(name).includes(search)));
  const visibleGroups = groups.map(({ name, icon }) => ({
    name, icon,
    items: components.filter(c => groupName(c) === name &&
      [t(name), c.title, c.className, c.figmaName, c.id, c.category, ...(c.tags ?? [])]
        .some(value => value && normalize(value).includes(search)))
      .sort((a, b) => a.title.localeCompare(b.title, lang)),
  })).filter(group => group.items.length || (group.name === 'Foundations' && matches.length));
  const build = manifest?.build;
  const motionLabel = t(paused ? 'Play animations' : 'Pause animations');
  const MotionIcon = paused ? Play : Pause;
  const galleryLink = !gallery && <a className="pg-button pg-return" href="#view=gallery" aria-label={t('Gallery')} onClick={() => setShowNav(false)}>
        <LayoutGrid size={16}/><span>{t('Gallery')}</span></a>;
  return <div className="pg">
    <header>
      <button className="pg-button pg-menu" aria-label={t('Components')} aria-controls="pg-nav"
        aria-expanded={showNav} onClick={() => setShowNav(!showNav)}><Menu size={18}/></button>
      {galleryLink}
      <BrandLogo size={26} /> <strong>Playground</strong>
      {build?.branch && <span className="pg-version"><GitBranch size={14} aria-hidden="true" />{build.branch}</span>}
      <button className="pg-button" onClick={() => setLang(lang === 'pt' ? 'en' : 'pt')}>{lang === 'pt' ? 'EN' : 'PT'}</button>
      <button className="pg-button" aria-label={t('Switch interface theme')} onClick={() => setLight(!light)}>
        {light ? <Moon size={16}/> : <Sun size={16}/>}
      </button>
    </header>
    <nav id="pg-nav" aria-label={t('Components')}>
      {galleryLink}
      {!gallery && searchField}
      <div className="pg-list">
        {manifest && !visibleGroups.length && <p>{t('No components match.')}</p>}
        {visibleGroups.map(({ name, icon: Icon, items }) => {
          const expanded = !(search ? searchClosed : closed).includes(name);
          const toggle = search ? setSearchClosed : setClosed;
          const Chevron = expanded ? ChevronDown : ChevronRight;
          return <div key={name} className="catalog-kind">
            <h2><button type="button" className="catalog-kind-toggle" aria-expanded={expanded}
              onClick={() => toggle(prev => expanded ? [...prev, name] : prev.filter(n => n !== name))}>
              {t(name)}<Chevron size={15} aria-hidden="true"/>
            </button></h2>
            {expanded && name === 'Foundations' && matches.map(({ id, label }) =>
              <a key={id} href={'#' + new URLSearchParams({ view: 'tokens', category: id })}
                onClick={() => setShowNav(false)} aria-current={showTokens && selectedCategory?.id === id ? 'page' : undefined}>
                <Icon size={15} aria-hidden="true"/>{label}
              </a>)}
            {expanded && items.map(c => <a key={c.id} onClick={() => setShowNav(false)} href={'#' + new URLSearchParams({ component: c.id })}
              aria-current={!showTokens && selected === c ? 'page' : undefined}><Icon size={15} aria-hidden="true"/>{c.title}</a>)}
          </div>;
        })}
      </div>
    </nav>
    <main key={showTokens ? 'tokens:' + selectedCategory?.id : selected?.id}>
      {!manifest ? <p role="status">{manifest === undefined ? t('Loading…') : t('No published Playground yet.')}</p>
        : showTokens ? <div className="pg-tokens"><h1>{selectedCategory?.label ?? t('Tokens')}</h1>
          {(selectedCategory ? [selectedCategory] : categories).map(({ id: category, label, entries }) => <section key={category}>
            {!selectedCategory && <h2>{label}</h2>}
            {entries.map(token => <div key={token.ref}>
              <code>{token.ref}</code><span>{token.value}</span>
              {category === 'spacing' && <i style={{ width: Number(token.value) }}/>}
              {category === 'radius' && <i style={{ borderRadius: Number(token.value) }}/>}
              {category === 'color' && <i style={{ backgroundColor: tokenColor(token.value) }}/>}
            </div>)}
          </section>)}
        </div>
        : !selected ? <div className="pg-gallery" ref={el => { if (el) el.scrollTop = galleryScroll.current; }}
            onScroll={e => { galleryScroll.current = e.currentTarget.scrollTop; }}>
          <div className="pg-gallery-tools">
            <h1>{t('Gallery')}</h1>
            {searchField}
            <button className="pg-button" aria-label={motionLabel} title={motionLabel} onClick={() => setPaused(!paused)}><MotionIcon size={16}/></button>
          </div>
          {!visibleGroups.length && <p role="status">{t('No components match.')}</p>}
          {manifest && <GalleryRuntime src={`./${snapshot}/?gallery=1&v=${encodeURIComponent(build?.sha || 'latest')}`}>
          {visibleGroups.map(({ name, items, icon: Icon }) => <section key={name}>
            <h2><Icon size={16}/>{t(name)} <span>{name === 'Foundations' ? matches.length : items.length}</span></h2>
            <div className="pg-grid">
              {name === 'Foundations' && matches.map(({ id, label, entries }) =>
                <a key={id} className="pg-card" href={'#' + new URLSearchParams({ view: 'tokens', category: id })}>
                  <TokenPreview entries={entries}/>
                  <strong>{label}</strong>
                </a>)}
              {items.map(c => {
                const first = c.stories[0];
                const url = first && buildEmbedUrl({ branchSlug: snapshot, componentId: c.id, storyId: first.id,
                  stageTheme: light ? 'light' : 'dark', textScale: 1, background: 'surface', zoom: 1,
                  version: build?.sha || 'latest', reloadKey: 0 });
                return <a key={c.id} className="pg-card" href={'#' + new URLSearchParams({ component: c.id })}>
                  {url ? <GalleryPreview screen={name === 'Components' ? undefined : c.viewport ?? { width: 390, height: 844 }}
                    url={url + (paused ? '&pauseMotion=1' : '')}/>
                    : <span className="pg-thumb">{t('No examples available.')}</span>}
                  <strong>{c.className || c.title}</strong>
                  {c.figmaName && <span>Figma · {c.figmaName}</span>}
                </a>;
              })}
            </div>
          </section>)}
          </GalleryRuntime>}
        </div>
        : story ? <div className="pg-example">
            <Example key={params.has('version') ? hash : 'catalog'}
              shared={params.has('version') && selected.id === params.get('component') && story.id === params.get('story') ? params : undefined}
              component={selected} story={story} report={report}
              version={build?.sha || build?.shortSha || 'latest'}/>
          </div> : <><h1>{selected.title}</h1><p>{t('No examples available.')}</p></>}
    </main>
  </div>;
}

function Example({ component, story, report, version, shared }: {
  shared?: URLSearchParams;
  component: ManifestComponent; story: ManifestStory; report: A11yReport | null; version: string;
}) {
  const { t, lang } = useI18n();
  const current = shared?.get('version') === version ? shared : undefined;
  const [requesting, setRequesting] = useState(false);
  const [region, setRegion] = useState(() => readMark(current?.get('mark') ?? null));
  const [delivery, setDelivery] = useState<'editing' | 'sending' | 'sent'>('editing');
  const sending = delivery === 'sending';
  useEffect(() => {
    if (!requesting) return;
    const background = document.querySelectorAll<HTMLElement>('.pg > header, .pg > nav, .pg-tools');
    background.forEach(el => { el.inert = true; });
    const button = trigger.current;
    document.querySelector<HTMLElement>('.pg-mark')?.focus({ preventScroll: true });
    return () => {
      background.forEach(el => { el.inert = false; });
      button?.focus();
    };
  }, [requesting]);
  const pendingProps = useRef(current?.get('props'));
  const pendingBrand = useRef(current?.get('brand'));
  const trigger = useRef<HTMLButtonElement>(null);
  const closeRequest = () => {
    setRequesting(false);
    setRegion(undefined);
    setDelivery('editing');
  };
  const [previousStory, setPreviousStory] = useState(story);
  const [theme, setTheme] = useState<StageTheme>((current?.get('theme') ?? (story.defaultDark ? 'dark' : 'light')) === 'dark' ? 'dark' : 'light');
  const initialScale = Number(current?.get('scale'));
  const [scale, setScale] = useState(initialScale >= 0.5 && initialScale <= 5 ? initialScale : 1);
  const tabs = [
    { id: 'props', label: t('Props'), icon: SlidersHorizontal },
    { id: 'code', label: t('Implementation'), icon: CodeXml },
    { id: 'a11y', label: t('Accessibility'), icon: AudioLines },
  ] as const;
  const [tab, setTab] = useState<typeof tabs[number]['id']>('props');
  const [load, setLoad] = useState<FrameLoadInfo>({ status: 'loading' });
  const [retry, setRetry] = useState(0);
  const [knobs, setKnobs] = useState<KnobDescriptor[]>([]);
  const [values, setValues] = useState<KnobValues>({});
  const [brands, setBrands] = useState<BrandPresetOption[]>([]);
  const [brand, setBrand] = useState<string>();
  const [error, setError] = useState('');
  const [measure, pane] = useElementSize<HTMLDivElement>();
  const [expanded, setExpanded] = useState(false);
  const [zoom, setZoom] = useState(0);
  if (previousStory !== story) {
    setPreviousStory(story);
    setDelivery('editing');
    setRequesting(false);
    setRegion(undefined);
    setTheme(story.defaultDark ? 'dark' : 'light');
    setValues({});
    setKnobs([]);
    setError('');
    setLoad({ status: 'loading' });
  }
  const page = component.viewport ?? { width: 390, height: 844 };
  const automatic = pane && pane.width > 32 && pane.height > 48
    ? Math.min(1, (pane.width - 32) / page.width, (pane.height - 48) / page.height)
    : 1;
  const magnification = requesting ? automatic : zoom || automatic;
  useEffect(() => {
    if (!expanded) return;
    const close = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setExpanded(false);
    };
    window.addEventListener('keydown', close);
    return () => window.removeEventListener('keydown', close);
  }, [expanded]);
  const model = a11yPanelModel(report, null, component.id, story.id, scale);
  const reading = model?.story === story.id ? model : null;
  const scales = [...new Set([1, 1.5, 2, ...(reading?.scales ?? [])])].sort((a,b) => a-b);
  const code = playgroundCode(story, values);
  return <>
    <div className="pg-tools">
    <div className="pg-title">
      <h1>{component.title}</h1>
      <button ref={trigger} className="pg-button" aria-haspopup="dialog"
        disabled={load.status !== 'ready'}
        onClick={() => { setExpanded(false); setRequesting(true); }}>
        <MessageCirclePlus size={16} aria-hidden="true"/>{t('Request an improvement')}
      </button>
    </div>
    <div className="pg-field">{t('Story')}<PlaygroundChoice label={t('Story')} value={story.id}
      options={component.stories.map(s => ({ value: s.id, label: s.name }))}
      onChange={id => { location.hash = new URLSearchParams({ component: component.id, story: id }).toString(); }}/></div>
    {brands.length > 1 && <div className="pg-field">{t('Brand')}<PlaygroundChoice label={t('Brand')}
      value={brand ?? brands[0].id} onChange={setBrand} options={brands.map(b => ({ value: b.id, label: b.name }))}/></div>}
    <div className="pg-field">{t('Text scale')}<PlaygroundChoice label={t('Text scale')} value={String(scale)}
      onChange={s => setScale(Number(s))} options={scales.map(s => ({ value: String(s), label: s + '×' }))}/></div>
    <button className="pg-button" aria-pressed={theme === 'dark'} aria-label={t('Toggle component Light / Dark')}
      onClick={() => setTheme(theme === 'light' ? 'dark' : 'light')}>
      {theme === 'light' ? <Sun size={15}/> : <Moon size={15}/>}<span>{t(theme === 'light' ? 'Light' : 'Dark')}</span>
    </button>
    <div className="pg-view">
      <div className="pg-field">{t('Zoom')}<PlaygroundChoice label={t('Zoom')} value={String(zoom)}
        onChange={s => setZoom(Number(s))} options={[{ value: '0', label: t('Fit') },
          ...[.75, 1, 1.25, 1.5, 2, 3].map(n => ({ value: String(n), label: n * 100 + '%' }))]}/></div>
      <button className="pg-button" aria-label={t(expanded ? 'Restore panels' : 'Expand preview')}
        title={t(expanded ? 'Restore panels' : 'Expand preview')} aria-pressed={expanded}
        disabled={requesting} onClick={() => setExpanded(!expanded)}>
        {expanded ? <Minimize2 size={16}/> : <Maximize2 size={16}/>}
      </button>
    </div>
    </div>
    <div className="pg-stage" role={requesting ? 'dialog' : undefined}
      aria-modal={requesting || undefined} aria-labelledby={requesting ? 'request-title' : undefined}
      onKeyDown={e => { if (requesting && !sending && e.key === 'Escape') closeRequest(); }}>
      {requesting && <div className="pg-request-heading">
        <h2 id="request-title"><MessageCirclePlus size={18}/>{t('Request an improvement')}</h2>
        <button className="pg-button" disabled={sending} onClick={closeRequest} aria-label={t('Close request')}><X size={16}/></button>
      </div>}
      {requesting && <p id="mark-guide">{t('Click to drop a pin or drag to mark an area.')}</p>}
      <div className="pg-frame" ref={measure}>
        <PreviewFrame key={story.id} role="catalog" branchSlug={snapshot} version={version} reloadKey={retry}
          isStandaloneDemo={false} restrictTopNavigation componentId={component.id} storyId={story.id}
          stageTheme={theme} textScale={scale} background="surface" zoom={1}
          brand={brand}
          pageFrame={{ ...page, scale: magnification, keepPadding: !component.viewport }}
          overlayInteractive={requesting}
          overlay={requesting ? <RequestMark region={region} setRegion={setRegion} locked={delivery !== 'editing'}/> : region && <CaptureMark region={region}/>}
          knobValues={values} loadInfo={load} onLoadInfoChange={setLoad} onKnobsDiscovered={items => {
            setKnobs(items);
            if (pendingProps.current && items.length) {
              const restored = readProps(pendingProps.current, items);
              pendingProps.current = null;
              if (restored) setValues(restored);
              else setError(t('Shared properties could not be restored.'));
            }
          }}
          onBrandsDiscovered={items => {
            setBrands(items);
            if (pendingBrand.current && items.some(item => item.id === pendingBrand.current)) {
              setBrand(pendingBrand.current);
              pendingBrand.current = null;
            }
          }} onInvalidKnobs={(message, previous) => {
            setError(message); setValues(previous ?? {});
          }} onRetry={() => setRetry(n => n + 1)} />
      </div>
      <aside className="pg-docs" aria-label={component.title}>
        {requesting ? <PlaygroundRequest title={component.title + ' · ' + story.name}
          context={{ component: component.id, story: story.id, version, theme, scale, brand, region, values }}
          clear={() => setRegion(undefined)} close={closeRequest} delivery={delivery} setDelivery={setDelivery}/> : <>
        {shared && !current && <p role="status">{t('This request refers to a different version. Showing the current example.')}</p>}
        {region && <button className="pg-button" onClick={() => setRegion(undefined)}>{t('Clear mark')}</button>}
        <div className="inspector-tabs">
          <InspectorTabs tabs={tabs} activeTab={tab} onChangeTab={setTab}/>
        </div>
        <div key={tab} role="tabpanel" aria-labelledby={`inspector-tab-${tab}`} tabIndex={0}>
          {tab === 'props' && <>
            {component.description && <p>{component.description}</p>}
            {knobs.length > 0 ? <KnobsPanel playground knobs={knobs} values={values}
              onChange={(id, value) => { setValues({ ...values, [id]: value }); setError(''); }}
              onReset={() => { setValues({}); setError(''); }}/>
              : <p>{t(load.status === 'loading' ? 'Loading…' : 'No editable properties for this story.')}</p>}
            {error && <p role="alert">{error}</p>}
          </>}
          {tab === 'code' && <section>
            {code ? <WidgetCode key={code} code={code}/> : <>
              <p>{t(story.code ? 'Code unavailable for these properties.' : 'No code example published for this story.')}</p>
              {component.sourcePaths?.map(path => <code key={path}>{path}</code>)}
            </>}
          </section>}
          {tab === 'a11y' && <section>
            {reading?.scale === scale ? <>
              <p>{t('Captured with the original properties at {scale}×.', { scale: reading.scale })}</p>
              <A11yPanel comparing={false} key={lang + reading.scale} model={reading}/>
            </> : <p>{t('No accessibility report for this story.')}</p>}
          </section>}
        </div>
        </>}
      </aside>
    </div>
  </>;
}

function WidgetCode({ code }: { code: string }) {
  const { t } = useI18n();
  const [copy, setCopy] = useState('');
  return <>
    <pre>{code}</pre>
    <button className="pg-button" onClick={async () => {
      try { await navigator.clipboard.writeText(code); setCopy('Code copied'); }
      catch { setCopy('Select and copy the example manually.'); }
    }}><Copy size={14}/>{t('Copy code')}</button> <span role="status">{t(copy)}</span>
  </>;
}
