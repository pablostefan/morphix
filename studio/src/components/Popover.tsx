import React, { useEffect, useRef, useState } from 'react';

interface PopoverProps {
  id: string;
  align?: 'left' | 'right';
  trigger: (props: {
    open: boolean;
    toggle: () => void;
  }) => React.ReactNode;
  children: (close: () => void) => React.ReactNode;
}

/** Small anchored menu that closes on outside click or Escape. */
export const Popover: React.FC<PopoverProps> = ({
  id,
  align = 'left',
  trigger,
  children,
}) => {
  const [open, setOpen] = useState(false);
  const anchorRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (e: PointerEvent) => {
      if (
        anchorRef.current &&
        e.target instanceof Node &&
        !anchorRef.current.contains(e.target)
      ) {
        if (
          document.activeElement instanceof HTMLElement &&
          anchorRef.current.contains(document.activeElement)
        ) {
          document.activeElement.blur();
        }
        setOpen(false);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    window.addEventListener('pointerdown', onPointerDown);
    window.addEventListener('keydown', onKeyDown);
    return () => {
      window.removeEventListener('pointerdown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [open]);

  return (
    <div className="popover-anchor" ref={anchorRef}>
      {trigger({ open, toggle: () => setOpen((prev) => !prev) })}
      {open && (
        <div id={id} className={`popover-menu ${align}`} role="menu">
          {children(() => setOpen(false))}
        </div>
      )}
    </div>
  );
};
