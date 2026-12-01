/**
 * The layout group: card, section, columns, accordion and footer. The containers draw their
 * children through `ctx.renderChildren`; none of them walks the document itself.
 */
import { Accordion, AccordionItem, AccordionPanel, AccordionTrigger } from '@adh-sdk/ui/components/accordion';
import { Card, CardDescription, CardTitle } from '@adh-sdk/ui/components/card';
import { ColumnGrid, type ColumnSplit } from '@adh-sdk/ui/components/column-grid';
import { ExternalLink } from '@adh-sdk/ui/components/external-link';
import { SectionLabel } from '@adh-sdk/ui/components/section-label';
import { Separator } from '@adh-sdk/ui/components/separator';
import { siteSafeHref } from '../sinks';
import { SiteMarkdownText } from './site-text';
import {
  booleanProp,
  ElementShapeError,
  linkValue,
  optionalString,
  requireEnum,
  requireString,
  type ElementAdapter,
} from './types';

const card: ElementAdapter = (props, ctx) => {
  const heading = optionalString(props, 'title');
  const subheading = optionalString(props, 'subtitle');
  return (
    <Card className="gap-3 rounded-[10px] px-[18px] py-4">
      {heading || subheading ? (
        <div className="flex flex-col gap-1">
          {heading ? <CardTitle>{heading}</CardTitle> : null}
          {subheading ? <CardDescription>{subheading}</CardDescription> : null}
        </div>
      ) : null}
      {ctx.children.length > 0 ? <div className="flex flex-col gap-3">{ctx.renderChildren(ctx.children)}</div> : null}
    </Card>
  );
};

// An eyebrow title over a rule, then the description and the children. As an accordion's panel,
// the panel's trigger already shows the title, so the section draws only its body.
const section: ElementAdapter = (props, ctx) => {
  const heading = optionalString(props, 'title');
  const about = optionalString(props, 'description');
  const body = (
    <>
      {about ? <p className="m-0 text-sm text-apt-text-muted">{about}</p> : null}
      {ctx.children.length > 0 ? <div className="flex flex-col gap-3">{ctx.renderChildren(ctx.children)}</div> : null}
    </>
  );
  if (ctx.panel) return <div className="flex flex-col gap-2">{body}</div>;
  return (
    <section className="flex flex-col gap-2">
      {heading ? (
        <div className="flex flex-col gap-1">
          <SectionLabel>{heading}</SectionLabel>
          <Separator />
        </div>
      ) : null}
      {body}
    </section>
  );
};

const SPLITS: readonly ColumnSplit[] = ['equal', 'wide-first', 'wide-last'];

const columns: ElementAdapter = (props, ctx) => {
  const split = requireEnum(props, 'split', SPLITS);
  return <ColumnGrid split={split}>{ctx.renderChildren(ctx.children)}</ColumnGrid>;
};

// One panel per section child, labelled by that section's title; the first starts open when
// `openFirst`, and one panel is open at a time. Each panel's key and value lead with its position,
// so a child id listed twice still gives two panels with their own keys and their own open state.
const panelValue = (i: number, id: string): string => `${i}:${id}`;

const accordion: ElementAdapter = (props, ctx) => {
  const openFirst = booleanProp(props, 'openFirst', true);
  const first = ctx.children[0];
  return (
    <Accordion defaultValue={openFirst && first !== undefined ? [panelValue(0, first)] : []}>
      {ctx.children.map((id, i) => {
        const childTitle = ctx.childProps(id)?.title;
        const label = typeof childTitle === 'string' && childTitle !== '' ? childTitle : `Section ${i + 1}`;
        const value = panelValue(i, id);
        return (
          <AccordionItem key={value} value={value}>
            <AccordionTrigger>{label}</AccordionTrigger>
            <AccordionPanel>{ctx.renderChildren([id], { panel: true })}</AccordionPanel>
          </AccordionItem>
        );
      })}
    </Accordion>
  );
};

const footer: ElementAdapter = (props) => {
  const text = requireString(props, 'text');
  const rawLinks: unknown = props.links ?? [];
  if (!Array.isArray(rawLinks)) throw new ElementShapeError('links must be a list');
  const links = rawLinks.map((value: unknown, i: number) => linkValue(value, `links[${i}]`));
  return (
    <footer className="flex flex-wrap items-baseline justify-between gap-3 border-t border-apt-border pt-2.5 text-[0.72rem] text-apt-text-dim">
      <SiteMarkdownText text={text} className="min-w-0" />
      {links.length > 0 ? (
        <span className="flex flex-wrap items-baseline gap-3">
          {links.map((link, i) => {
            const href = siteSafeHref(link.url);
            return href ? (
              <ExternalLink key={i} href={href} glyph={false} className="text-[0.72rem]">
                {link.label}
              </ExternalLink>
            ) : (
              <span key={i}>{link.label}</span>
            );
          })}
        </span>
      ) : null}
    </footer>
  );
};

/** The layout group's adapters, by element type. */
export const LAYOUT_ADAPTERS: Readonly<Record<string, ElementAdapter>> = {
  card,
  section,
  columns,
  accordion,
  footer,
};
