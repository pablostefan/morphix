import { useEffect, useId, useRef, useState } from 'react';
import { Check, ChevronDown } from 'lucide-react';

type Option = { value: string; label: string };

export function PlaygroundChoice({ id, label, options, value, onChange }: {
  id?: string; label: string; options: Option[]; value: string; onChange: (value: string) => void;
}) {
  const menuId = useId();
  const trigger = useRef<HTMLButtonElement>(null);
  const menu = useRef<HTMLDivElement>(null);
  const [open, setOpen] = useState(false);
  useEffect(() => {
    if (!open) return;
    const anchor = trigger.current?.getBoundingClientRect();
    const close = (e: Event) => {
      const rect = trigger.current?.getBoundingClientRect();
      if (e.type === 'resize' || rect?.bottom !== anchor?.bottom || rect?.left !== anchor?.left) {
        menu.current?.hidePopover();
      }
    };
    // Flutter may take focus as a preview finishes loading under the open menu.
    const restoreMenuFocus = () => {
      const item = menu.current?.querySelector<HTMLButtonElement>(':focus, [aria-checked=true]');
      window.setTimeout(() => {
        if (menu.current?.matches(':popover-open') && document.activeElement?.matches('.preview-iframe')) {
          item?.focus({ preventScroll: true });
        }
      }, 0);
    };
    window.addEventListener('blur', restoreMenuFocus);
    window.addEventListener('scroll', close, true);
    window.addEventListener('resize', close);
    return () => {
      window.removeEventListener('blur', restoreMenuFocus);
      window.removeEventListener('scroll', close, true);
      window.removeEventListener('resize', close);
    };
  }, [open]);
  const current = options.find(o => o.value === value)?.label ?? value;
  if (options.length < 2) return <span className="pg-fixed" id={id}>{current}</span>;

  function positionMenu() {
    const list = menu.current!;
    const button = trigger.current!;
    button.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    if (button.getBoundingClientRect().bottom > innerHeight - 150) button.scrollIntoView({ block: 'center' });
    const rect = button.getBoundingClientRect();
    const width = Math.min(innerWidth - 24, Math.max(176, rect.width));
    const top = rect.bottom + 6;
    Object.assign(list.style, { width: width + 'px', top: top + 'px',
      left: Math.max(12, Math.min(rect.left, innerWidth - width - 12)) + 'px',
      maxHeight: Math.min(320, innerHeight - top - 12) + 'px' });
    requestAnimationFrame(() => {
      if (list.matches(':popover-open')) {
        (list.querySelector<HTMLButtonElement>('[aria-checked=true]') ?? list.querySelector('button'))?.focus();
      }
    });
  }

  return <>
    <button ref={trigger} type="button" id={id} className="pg-button pg-choice" aria-label={label + ' ' + current}
      aria-haspopup="menu" popoverTarget={menuId} aria-expanded={open}
      onKeyDown={e => {
        if (e.key === 'Escape' && menu.current?.matches(':popover-open')) {
          e.stopPropagation();
          menu.current.hidePopover();
        }
        if (['ArrowDown', 'ArrowUp'].includes(e.key)) {
          e.preventDefault();
          menu.current?.showPopover();
        }
      }}>
      <span>{current}</span><ChevronDown size={14}/>
    </button>
    <div ref={menu} id={menuId} popover="auto" role="menu" aria-label={label} className="popover-menu pg-options"
      onBeforeToggle={e => {
        if (e.newState === 'open') positionMenu();
        setOpen(e.newState === 'open');
      }}
      onKeyDown={e => {
        const list = e.currentTarget;
        if (e.key === 'Escape' || e.key === 'Tab') {
          e.stopPropagation();
          list.hidePopover();
          trigger.current?.focus();
          return;
        }
        const items = Array.from(list.querySelectorAll('button'));
        const index = items.indexOf(document.activeElement as HTMLButtonElement);
        const next = { ArrowUp: index - 1, ArrowDown: index + 1, Home: 0, End: items.length - 1 }[e.key];
        if (next !== undefined) { e.preventDefault(); items[(next + items.length) % items.length].focus(); }
      }}>
      {options.map(o => <button key={o.value} type="button" role="menuitemradio" tabIndex={-1}
        aria-checked={value === o.value} className="menu-item" onClick={() => {
          menu.current?.hidePopover();
          trigger.current?.focus();
          onChange(o.value);
        }}><span className="menu-item-label">{o.label}</span>{value === o.value && <Check size={15}/>}</button>)}
    </div>
  </>;
}
