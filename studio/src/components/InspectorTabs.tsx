import type { LucideIcon } from 'lucide-react';

interface Tab<Id extends string> {
  id: Id;
  label: string;
  icon: LucideIcon;
  title?: string;
  alert?: boolean;
}

export function InspectorTabs<Id extends string>({ tabs, activeTab, onChangeTab }: {
  tabs: readonly Tab<Id>[];
  activeTab: Id;
  onChangeTab: (tab: Id) => void;
}) {
  return (
    <div className="inspector-tab-list" role="tablist">
      {tabs.map(({ id, label, icon: Icon, title = label, alert }, index) => {
        const active = activeTab === id;
        return (
          <button
            key={id}
            id={`inspector-tab-${id}`}
            type="button"
            role="tab"
            title={title}
            aria-label={title}
            aria-selected={active}
            tabIndex={active ? 0 : -1}
            className={`inspector-tab ${active ? 'active' : ''}`}
            onClick={() => onChangeTab(id)}
            onKeyDown={(event) => {
              const next = event.key === 'ArrowRight' ? index + 1
                : event.key === 'ArrowLeft' ? index - 1
                : event.key === 'Home' ? 0 : event.key === 'End' ? tabs.length - 1 : null;
              if (next === null) return;
              event.preventDefault();
              const target = tabs[(next + tabs.length) % tabs.length].id;
              onChangeTab(target);
              document.getElementById(`inspector-tab-${target}`)?.focus();
            }}
          >
            <Icon size={16} aria-hidden="true" />
            {active && <span>{label}</span>}
            {alert && <span className="tab-alert" aria-hidden="true" />}
          </button>
        );
      })}
    </div>
  );
}
