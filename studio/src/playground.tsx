import { createRoot } from 'react-dom/client';
import { I18nProvider } from './lib/i18n';
import { Playground } from './PlaygroundApp';
import './styles/tokens.css';
import './styles/studio.css';
import './styles/playground.css';

createRoot(document.getElementById('root')!).render(<I18nProvider><Playground /></I18nProvider>);
