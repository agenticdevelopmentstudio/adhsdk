/**
 * The status group: progress-bar, checklist, phase-card, status-pill, log-stream, steps and alert.
 */
import { CircleAlert, TriangleAlert } from 'lucide-react';
import { LogTail } from '@adh-sdk/ui/blocks/log-tail';
import { StepTrack } from '@adh-sdk/ui/blocks/step-track';
import { Accordion, AccordionItem, AccordionPanel, AccordionTrigger } from '@adh-sdk/ui/components/accordion';
import { Alert, AlertDescription, AlertTitle } from '@adh-sdk/ui/components/alert';
import { Card } from '@adh-sdk/ui/components/card';
import { ExternalLink } from '@adh-sdk/ui/components/external-link';
import { Progress } from '@adh-sdk/ui/components/progress';
import { SectionLabel } from '@adh-sdk/ui/components/section-label';
import { StatusTag } from '@adh-sdk/ui/components/status-tag';
import { cn } from '@adh-sdk/ui/lib/utils';
import type { SiteTone } from '../catalog';
import { siteSafeHref } from '../sinks';
import { SITE_TONE_TO_FAMILY, siteStatusTone } from '../tones';
import {
  booleanProp,
  ElementShapeError,
  isPlainObject,
  linkValue,
  objectItems,
  optionalString,
  requireArray,
  requireEnum,
  requireNumber,
  requireObject,
  requireString,
  requireStringArray,
  SITE_TONES,
  type ElementAdapter,
} from './types';

function wholeCount(value: unknown, name: string): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0) {
    throw new ElementShapeError(`${name} must be a whole number`);
  }
  return value;
}

// Like ProgressSummary, but the count and the percentage are each optional (showCount, showPercent).
const progressBar: ElementAdapter = (props) => {
  const progress = requireObject(props, 'progress');
  const done = wholeCount(progress.done, 'progress.done');
  const total = wholeCount(progress.total, 'progress.total');
  const label = optionalString(props, 'label');
  const showPercent = booleanProp(props, 'showPercent', true);
  const showCount = booleanProp(props, 'showCount', true);
  const percent = total > 0 ? Math.min(100, Math.floor((done * 100) / total)) : 0;
  const count = label ? `${done} of ${total} ${label}` : `${done} of ${total}`;
  const complete = total > 0 && done >= total;
  return (
    <div className="flex flex-col gap-2">
      {showCount || showPercent ? (
        <div className="flex items-baseline justify-between gap-2 text-sm">
          <span className="text-apt-text">{showCount ? count : label}</span>
          {showPercent ? <span className="font-mono text-apt-text-muted">{`${percent}%`}</span> : null}
        </div>
      ) : null}
      <Progress value={percent} aria-label={count} indicatorClassName={complete ? 'bg-apt-green' : undefined} />
    </div>
  );
};

type SiteChecklistStatus = 'done' | 'active' | 'failed' | 'pending' | 'skipped';

interface SiteChecklistItem {
  text: string;
  status: SiteChecklistStatus;
  detail?: string;
}

const CHECKLIST_STATUSES: readonly SiteChecklistStatus[] = ['done', 'active', 'failed', 'pending', 'skipped'];

// The mockup's `.checklist` rows: a glyph per status, the text, and the detail at the right.
const CHECKLIST_LOOK: Record<SiteChecklistStatus, { glyph: string; glyphClass: string; rowClass: string }> = {
  done: { glyph: '✓', glyphClass: 'text-apt-green', rowClass: 'text-apt-text-muted' },
  active: { glyph: '▶', glyphClass: 'text-apt-gold', rowClass: 'text-apt-text' },
  failed: { glyph: '✗', glyphClass: 'text-apt-red', rowClass: 'text-apt-text' },
  pending: { glyph: '·', glyphClass: 'text-apt-text-dim', rowClass: 'text-apt-text' },
  skipped: { glyph: '–', glyphClass: 'text-apt-text-dim', rowClass: 'text-apt-text-dim line-through' },
};

function checklistItems(value: unknown[]): SiteChecklistItem[] {
  return objectItems(value, 'items').map((item) => {
    const { text, status, detail } = item;
    if (typeof text !== 'string') throw new ElementShapeError('each item needs text');
    if (typeof status !== 'string' || !(CHECKLIST_STATUSES as readonly string[]).includes(status)) {
      throw new ElementShapeError(`an item status must be one of ${CHECKLIST_STATUSES.join(', ')}`);
    }
    if (detail !== undefined && detail !== null && typeof detail !== 'string') {
      throw new ElementShapeError('an item detail must be text');
    }
    const row: SiteChecklistItem = { text, status: status as SiteChecklistStatus };
    if (typeof detail === 'string') row.detail = detail;
    return row;
  });
}

function SiteChecklistRows({ items, className }: { items: readonly SiteChecklistItem[]; className?: string }) {
  return (
    <ul className={cn('m-0 flex list-none flex-col p-0 text-[0.8rem]', className)}>
      {items.map((item, i) => {
        const look = CHECKLIST_LOOK[item.status];
        return (
          <li key={i} data-status={item.status} className={cn('flex items-baseline gap-2.5 py-[3px]', look.rowClass)}>
            <span aria-hidden className={cn('w-[1.1em] shrink-0 text-center', look.glyphClass)}>
              {look.glyph}
            </span>
            <span className="sr-only">{`${item.status}: `}</span>
            <span className="min-w-0">{item.text}</span>
            {item.detail ? (
              <small className="ml-auto whitespace-nowrap text-[0.72rem] text-apt-text-dim">{item.detail}</small>
            ) : null}
          </li>
        );
      })}
    </ul>
  );
}

const checklist: ElementAdapter = (props) => {
  const items = checklistItems(requireArray(props, 'items'));
  const heading = optionalString(props, 'title');
  return (
    <div className="flex flex-col gap-1">
      {heading ? <SectionLabel>{heading}</SectionLabel> : null}
      <SiteChecklistRows items={items} />
    </div>
  );
};

const PHASE_PANEL = 'phases';

// A Card whose head folds the checklist rows away, with "n of m done" at the right.
const phaseCard: ElementAdapter = (props) => {
  const heading = requireString(props, 'title');
  const items = checklistItems(requireArray(props, 'items'));
  const folded = booleanProp(props, 'folded', false);
  const done = items.filter((item) => item.status === 'done').length;
  return (
    <Card className="gap-0 rounded-[10px] py-0">
      <Accordion defaultValue={folded ? [] : [PHASE_PANEL]}>
        <AccordionItem value={PHASE_PANEL} className="border-b-0">
          <AccordionTrigger className="px-3.5 py-2.5 text-[0.85rem]">
            <span className="flex flex-1 items-baseline justify-between gap-2">
              <span>{heading}</span>
              <span className="text-xs font-normal text-apt-text-muted">{`${done} of ${items.length} done`}</span>
            </span>
          </AccordionTrigger>
          <AccordionPanel className="border-t border-apt-border">
            <SiteChecklistRows items={items} className="px-3.5 pt-2" />
          </AccordionPanel>
        </AccordionItem>
      </Accordion>
    </Card>
  );
};

function pillTones(value: unknown): Record<string, SiteTone> | undefined {
  if (value === undefined || value === null) return undefined;
  if (!isPlainObject(value)) throw new ElementShapeError('tones must be an object');
  for (const tone of Object.values(value)) {
    if (typeof tone !== 'string' || !(SITE_TONES as readonly string[]).includes(tone)) {
      throw new ElementShapeError(`each tone must be one of ${SITE_TONES.join(', ')}`);
    }
  }
  return value as Record<string, SiteTone>;
}

const statusPill: ElementAdapter = (props) => {
  const status = requireString(props, 'status');
  const tone = siteStatusTone(status, pillTones(props.tones));
  return <StatusTag status={status} tone={SITE_TONE_TO_FAMILY[tone]} />;
};

const logStream: ElementAdapter = (props, ctx) => {
  const stream = requireString(props, 'stream');
  const lines = Object.hasOwn(ctx.logs, stream) ? ctx.logs[stream] : [];
  if (!Array.isArray(lines)) throw new ElementShapeError(`log stream ${stream} must be a list of lines`);
  return (
    <LogTail
      lines={lines}
      title={optionalString(props, 'title')}
      numbered={booleanProp(props, 'numbered', true)}
      timestamps={booleanProp(props, 'timestamps', true)}
      maxLines={requireNumber(props, 'maxLines')}
      emptyLabel="No log lines yet."
    />
  );
};

// `current` is an index from 0 or a step's name; a name the steps do not hold means none has started.
const steps: ElementAdapter = (props) => {
  const names = requireStringArray(props, 'steps');
  const current = props.current;
  let index: number;
  if (typeof current === 'number' && Number.isInteger(current) && current >= 0) index = current;
  else if (typeof current === 'string') index = names.indexOf(current);
  else throw new ElementShapeError('current must be a step index or a step name');
  return <StepTrack steps={names} current={index} />;
};

const alert: ElementAdapter = (props) => {
  const text = requireString(props, 'text');
  const tone = requireEnum(props, 'tone', ['warning', 'error'] as const);
  const heading = optionalString(props, 'title');
  const link = props.link === undefined || props.link === null ? undefined : linkValue(props.link, 'link');
  const href = link ? siteSafeHref(link.url) : undefined;
  const Icon = tone === 'error' ? CircleAlert : TriangleAlert;
  return (
    <Alert variant={tone}>
      <Icon aria-hidden />
      {heading ? <AlertTitle>{heading}</AlertTitle> : null}
      <AlertDescription className="text-apt-text">
        <span className="whitespace-pre-wrap">{text}</span>
        {link ? (
          <span className="mt-1 flex flex-wrap items-baseline gap-2">
            {href ? (
              <ExternalLink href={href} className="text-xs">
                {link.label}
              </ExternalLink>
            ) : (
              <span className="text-xs text-apt-text">{link.label}</span>
            )}
            {link.note ? <span className="text-xs text-apt-text-dim">{link.note}</span> : null}
          </span>
        ) : null}
      </AlertDescription>
    </Alert>
  );
};

/** The status group's adapters, by element type. */
export const STATUS_ADAPTERS: Readonly<Record<string, ElementAdapter>> = {
  'progress-bar': progressBar,
  checklist,
  'phase-card': phaseCard,
  'status-pill': statusPill,
  'log-stream': logStream,
  steps,
  alert,
};
