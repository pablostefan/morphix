import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { I18nProvider } from "./lib/i18n";
import { App } from './App';
import './styles/tokens.css';
import './styles/studio.css';

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <I18nProvider><App /></I18nProvider>
  </StrictMode>,
);
