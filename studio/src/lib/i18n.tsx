import React, { createContext, useCallback, useContext, useMemo, useState } from 'react';
import { PT } from './pt';

export type Lang = 'pt' | 'en';
type Vars = Record<string, string | number>;
export type TFn = (en: string, vars?: Vars) => string;

const STORAGE_KEY = 'morphix_studio_lang';

function initialLang(): Lang {
  const fromUrl = new URLSearchParams(window.location.search).get('lang');
  if (fromUrl === 'pt' || fromUrl === 'en') return fromUrl;
  const saved = window.localStorage.getItem(STORAGE_KEY);
  if (saved === 'pt' || saved === 'en') return saved;
  return 'pt';
}

function format(text: string, vars?: Vars): string {
  if (!vars) return text;
  return text.replace(/\{(\w+)\}/g, (_, k) => String(vars[k] ?? ''));
}

interface I18nValue {
  lang: Lang;
  setLang: (lang: Lang) => void;
  t: TFn;
}

const I18nContext = createContext<I18nValue>({
  lang: 'pt',
  setLang: () => undefined,
  t: (en, vars) => format(PT[en] ?? en, vars),
});

/** Texts are written in English in the source and translated through the PT dictionary (default: Brazilian Portuguese). */
export const I18nProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [lang, setLangState] = useState<Lang>(initialLang);
  const setLang = useCallback((next: Lang) => {
    window.localStorage.setItem(STORAGE_KEY, next);
    document.documentElement.lang = next === 'pt' ? 'pt-BR' : 'en';
    setLangState(next);
  }, []);
  const t = useCallback<TFn>(
    (en, vars) => format(lang === 'pt' ? (PT[en] ?? en) : en, vars),
    [lang],
  );
  const value = useMemo(() => ({ lang, setLang, t }), [lang, setLang, t]);
  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
};

export const useI18n = (): I18nValue => useContext(I18nContext);
export const useT = (): TFn => useContext(I18nContext).t;
