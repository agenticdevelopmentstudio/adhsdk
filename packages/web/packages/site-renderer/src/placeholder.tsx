/**
 * What the renderer draws in place of an element it cannot draw: a dashed box naming the element
 * and why (`Chart: could not be drawn`, `Unknown element "gauge": not in this catalog`), so the rest
 * of the page still draws and the author can see what to fix.
 */
import { cn } from '@adh-sdk/ui/lib/utils';

export interface SiteElementPlaceholderProps {
  /** The element's catalog name (`Chart`), or the raw type when the catalog does not know it. */
  name: string;
  /** Why it is not drawn (`could not be drawn`). */
  reason: string;
  className?: string;
}

export function SiteElementPlaceholder({ name, reason, className }: SiteElementPlaceholderProps) {
  return (
    <div
      data-site-placeholder=""
      role="note"
      className={cn(
        'rounded-lg border border-dashed border-apt-border px-3 py-2 text-xs text-apt-text-muted',
        className,
      )}
    >
      {`${name}: ${reason}`}
    </div>
  );
}
