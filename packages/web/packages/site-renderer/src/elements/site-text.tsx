/**
 * The text group: title, subtitle, description, heading, markdown, callout, code, list and divider.
 * Each follows its card in the ADH Sites elements mockup.
 *
 * Named `site-text` rather than `text`: a shared tier already exports a `text` module.
 */
import { MarkdownRenderer } from '@adh-sdk/markdown';
import { Callout, type CalloutTone } from '@adh-sdk/ui/components/callout';
import { CodeSnippet } from '@adh-sdk/ui/components/code-snippet';
import { Separator } from '@adh-sdk/ui/components/separator';
import { cn } from '@adh-sdk/ui/lib/utils';
import { markdownIsSafe } from '../sinks';
import {
  booleanProp,
  ElementShapeError,
  optionalString,
  requireEnum,
  requireString,
  requireStringArray,
  type ElementAdapter,
} from './types';

/**
 * A markdown string from a site: rendered as markdown only when the markdown rule finds no fault,
 * and otherwise shown as plain text with its whitespace kept, never as markup.
 */
export function SiteMarkdownText({ text, className }: { text: string; className?: string }) {
  if (markdownIsSafe(text)) {
    return (
      <div className={className}>
        <MarkdownRenderer content={text} measure="fill" />
      </div>
    );
  }
  return <p className={cn('m-0 whitespace-pre-wrap', className)}>{text}</p>;
}

const title: ElementAdapter = (props) => (
  <h1 className="m-0 text-[1.4rem] font-bold leading-tight text-apt-text">{requireString(props, 'text')}</h1>
);

const subtitle: ElementAdapter = (props) => (
  <p className="m-0 text-[0.9rem] text-apt-text-muted">{requireString(props, 'text')}</p>
);

const description: ElementAdapter = (props) => (
  <p className="m-0 text-[0.85rem] text-apt-text-muted">{requireString(props, 'text')}</p>
);

const HEADING_SIZE: Record<2 | 3 | 4, string> = {
  2: 'text-lg',
  3: 'text-base',
  4: 'text-sm',
};

const heading: ElementAdapter = (props) => {
  const words = requireString(props, 'text');
  const level = props.level ?? 2;
  if (level !== 2 && level !== 3 && level !== 4) throw new ElementShapeError('level must be 2, 3 or 4');
  const Tag = `h${level}` as const;
  return (
    <Tag className={cn('m-0 border-b border-apt-border pb-1 font-bold text-apt-text', HEADING_SIZE[level])}>
      {words}
    </Tag>
  );
};

const markdown: ElementAdapter = (props) => (
  <SiteMarkdownText text={requireString(props, 'content')} className="text-[0.85rem] text-apt-text" />
);

const CALLOUT_TONES: readonly CalloutTone[] = ['info', 'success', 'warning'];

// The callout's tones are the Callout component's own three words, so they pass straight through.
const callout: ElementAdapter = (props) => {
  const note = requireString(props, 'text');
  const tone = requireEnum(props, 'tone', CALLOUT_TONES);
  const boldLine = optionalString(props, 'title');
  return (
    <Callout tone={tone} title={boldLine}>
      <SiteMarkdownText text={note} />
    </Callout>
  );
};

const code: ElementAdapter = (props) => (
  <CodeSnippet code={requireString(props, 'code')} language={optionalString(props, 'language')} />
);

const list: ElementAdapter = (props) => {
  const items = requireStringArray(props, 'items');
  const ordered = booleanProp(props, 'ordered', false);
  const Tag = ordered ? 'ol' : 'ul';
  return (
    <Tag className={cn('m-0 pl-[22px] text-[0.85rem] text-apt-text', ordered ? 'list-decimal' : 'list-disc')}>
      {items.map((item, i) => (
        <li key={i}>{item}</li>
      ))}
    </Tag>
  );
};

const divider: ElementAdapter = (props) => {
  const label = optionalString(props, 'label');
  if (!label) return <Separator className="my-3" />;
  return (
    <div className="my-3 flex items-center gap-3">
      <Separator className="flex-1" />
      <span className="shrink-0 text-xs text-apt-text-dim">{label}</span>
      <Separator className="flex-1" />
    </div>
  );
};

/** The text group's adapters, by element type. */
export const TEXT_ADAPTERS: Readonly<Record<string, ElementAdapter>> = {
  title,
  subtitle,
  description,
  heading,
  markdown,
  callout,
  code,
  list,
  divider,
};
