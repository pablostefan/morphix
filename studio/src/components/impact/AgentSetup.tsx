import { useRef, useState } from 'react';
import { Copy, Plug, X } from 'lucide-react';
import { useT } from '../../lib/i18n';

const clients = {
  opencode: 'OpenCode',
  copilot: 'GitHub Copilot CLI',
  codex: 'Codex',
  claude: 'Claude Code',
};

export function AgentSetup() {
  const t = useT();
  const dialog = useRef<HTMLDialogElement>(null);
  const [client, setClient] = useState<keyof typeof clients>('opencode');
  const [status, setStatus] = useState('');
  const commands = client === 'claude'
    ? '/plugin marketplace add pablostefan/morphix\n/plugin install morphix@morphix\n/mcp'
    : [
        'dart run morphix catalog build',
        `dart run morphix agents install --client ${client} --profile dev,review`,
        {
          opencode: 'opencode mcp list',
          copilot: 'copilot',
          codex: 'codex mcp get morphix',
        }[client],
      ].join('\n');

  async function copy() {
    try {
      await navigator.clipboard.writeText(commands);
      setStatus('Commands copied');
    } catch {
      setStatus('Could not copy to the clipboard');
    }
  }

  return (
    <>
      <button type="button" className="impact-nav-item agent-trigger" aria-haspopup="dialog"
        onClick={() => dialog.current?.showModal()}>
        <Plug size={15} aria-hidden />{t('Connect agent')}
      </button>
      <dialog ref={dialog} className="agent-setup" aria-labelledby="agent-title"
        onClose={() => setStatus('')}>
        <header>
          <h2 id="agent-title">{t('Connect agent')}</h2>
          <button type="button" className="action-btn" aria-label={t('Close guide')}
            onClick={() => dialog.current?.close()}><X size={16} /></button>
        </header>
        <label>{t('Client')}
          <select className="impact-select" value={client} onChange={event => {
            setClient(event.target.value as keyof typeof clients);
            setStatus('');
          }}>
            {Object.entries(clients).map(([id, name]) => <option key={id} value={id}>{name}</option>)}
          </select>
        </label>
        <p>{client === 'claude'
          ? t('Run dart run morphix catalog build in your project terminal. Enter each command below separately in Claude Code.')
          : t('Run these commands in the folder containing morphix.yaml. Requires the full Morphix SDK, a POSIX shell and Python 3.')}</p>
        <pre><code>{commands}</code></pre>
        <div>
          <button type="button" className="action-btn" onClick={copy}>
            <Copy size={14} aria-hidden />{t('Copy commands')}
          </button>
          <span role="status">{status && t(status)}</span>
        </div>
        <p>{client === 'copilot'
          ? t('The plugin includes skills and MCP. Open /mcp in Copilot to check the connection.')
          : client === 'codex'
          ? t('These commands connect the MCP server. Install skills separately from the marketplace.')
          : t('Once connected, ask the agent to find a button in the catalog.')}</p>
        <a href="https://github.com/pablostefan/morphix/blob/main/docs/agent-plugin.md"
          target="_blank" rel="noopener noreferrer">{t('Installation guide and troubleshooting')}</a>
      </dialog>
    </>
  );
}
