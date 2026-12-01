/**
 * The data group: stat-tile, table, key-value, badge, timeline and chart.
 */
import { EventTimeline, type TimelineEvent } from '@adh-sdk/ui/blocks/event-timeline';
import { SimpleChart, type SimpleChartSeries } from '@adh-sdk/ui/blocks/simple-chart';
import { Badge } from '@adh-sdk/ui/components/badge';
import { DataTable, type DataTableColumn } from '@adh-sdk/ui/components/data-table';
import { KeyValueList, type KeyValueItem } from '@adh-sdk/ui/components/key-value-list';
import type { SiteTone } from '../catalog';
import { SITE_TONE_TO_FAMILY } from '../tones';
import {
  ElementShapeError,
  isPlainObject,
  objectItems,
  optionalString,
  requireArray,
  requireEnum,
  requireString,
  requireStringArray,
  scalarText,
  SITE_TONES,
  type ElementAdapter,
} from './types';

// The mockup's `.tile`: an uppercase label, the value large, and a dim detail line.
const statTile: ElementAdapter = (props) => {
  const label = requireString(props, 'label');
  const value = props.value;
  if (typeof value !== 'string' && (typeof value !== 'number' || !Number.isFinite(value))) {
    throw new ElementShapeError('value must be text or a number');
  }
  const detail = optionalString(props, 'detail');
  return (
    <div className="rounded-[10px] border border-apt-border bg-apt-bg px-3.5 py-2.5">
      <div className="text-[0.6875rem] uppercase tracking-[0.05em] text-apt-text-muted">{label}</div>
      <div className="text-[1.35rem] font-bold leading-[1.3] text-apt-text">
        {typeof value === 'number' ? value.toLocaleString() : value}
      </div>
      {detail ? <div className="text-[0.7rem] text-apt-text-dim">{detail}</div> : null}
    </div>
  );
};

interface TableColumn {
  key: string;
  label: string;
  align?: 'left' | 'center' | 'right';
}

interface IndexedRow {
  id: string;
  row: Record<string, unknown>;
}

function tableColumns(value: unknown[]): TableColumn[] {
  return objectItems(value, 'columns').map((column) => {
    const { key, label, align } = column;
    if (typeof key !== 'string' || typeof label !== 'string') {
      throw new ElementShapeError('each column needs a key and a label');
    }
    if (align !== undefined && align !== 'left' && align !== 'center' && align !== 'right') {
      throw new ElementShapeError('a column align must be left, center or right');
    }
    return align ? { key, label, align } : { key, label };
  });
}

// Read-only: no selection, no reordering, no sorting.
const table: ElementAdapter = (props) => {
  const columns = tableColumns(requireArray(props, 'columns'));
  const rows: IndexedRow[] = objectItems(requireArray(props, 'rows'), 'rows').map((row, i) => ({
    id: String(i),
    row,
  }));
  const emptyText = optionalString(props, 'emptyText') ?? 'No rows.';
  const tableColumnsSpec: DataTableColumn<IndexedRow>[] = columns.map((column) => ({
    key: column.key,
    header: column.label,
    align: column.align === 'right' ? 'end' : column.align === 'center' ? 'center' : 'start',
    render: (entry: IndexedRow) => scalarText(entry.row[column.key], `rows.${column.key}`),
  }));
  return (
    <DataTable
      columns={tableColumnsSpec}
      rows={rows}
      getRowId={(entry) => entry.id}
      emptyLabel={emptyText}
      ariaLabel={columns.map((column) => column.label).join(', ')}
    />
  );
};

// Either an object of scalars (in its own key order) or an array of { label, value } pairs.
const keyValue: ElementAdapter = (props) => {
  const items = props.items;
  let pairs: KeyValueItem[];
  if (Array.isArray(items)) {
    pairs = objectItems(items, 'items').map((pair) => {
      if (typeof pair.label !== 'string') throw new ElementShapeError('each item needs a label');
      return { key: pair.label, value: scalarText(pair.value, 'items.value') };
    });
  } else if (isPlainObject(items)) {
    pairs = Object.entries(items).map(([key, value]) => ({ key, value: scalarText(value, 'items') }));
  } else {
    throw new ElementShapeError('items must be an object or a list of pairs');
  }
  return <KeyValueList items={pairs} />;
};

const badge: ElementAdapter = (props) => {
  const text = requireString(props, 'text');
  const tone = requireEnum<SiteTone>(props, 'tone', SITE_TONES);
  const family = SITE_TONE_TO_FAMILY[tone];
  // Badge has every family tone the site map yields; `muted` is the one it lacks.
  return <Badge variant={family === 'muted' ? 'neutral' : family}>{text}</Badge>;
};

// Times are free text ("13:44", "2026-11-28"), so they are ordered as text with numbers compared
// by value: ISO dates and clock times both sort correctly that way.
const timeline: ElementAdapter = (props) => {
  const events = objectItems(requireArray(props, 'events'), 'events').map((event) => {
    const { time, text, detail } = event;
    if (typeof time !== 'string' || typeof text !== 'string') {
      throw new ElementShapeError('each event needs a time and text');
    }
    if (detail !== undefined && detail !== null && typeof detail !== 'string') {
      throw new ElementShapeError('an event detail must be text');
    }
    return { time, text, detail: typeof detail === 'string' ? detail : undefined };
  });
  const order = requireEnum(props, 'order', ['newest-first', 'oldest-first'] as const);
  const sorted = [...events].sort((a, b) => {
    const byTime = a.time.localeCompare(b.time, undefined, { numeric: true });
    return order === 'newest-first' ? -byTime : byTime;
  });
  const timelineEvents: TimelineEvent[] = sorted.map((event) => ({
    time: event.time,
    title: event.text,
    detail: event.detail,
  }));
  return <EventTimeline events={timelineEvents} formatTime={(time) => time} emptyLabel="No events yet." />;
};

const chart: ElementAdapter = (props) => {
  const kind = requireEnum(props, 'kind', ['line', 'bar'] as const);
  const labels = requireStringArray(props, 'labels');
  const series: SimpleChartSeries[] = objectItems(requireArray(props, 'series'), 'series').map((entry) => {
    const { name, values } = entry;
    if (typeof name !== 'string' || !Array.isArray(values)) {
      throw new ElementShapeError('each series needs a name and values');
    }
    for (const value of values) {
      if (typeof value !== 'number' || !Number.isFinite(value)) {
        throw new ElementShapeError('series values must be numbers');
      }
    }
    return { name, values: values as number[] };
  });
  if (series.length === 0) throw new ElementShapeError('series must hold one or two series');
  return <SimpleChart kind={kind} labels={labels} series={series} caption={optionalString(props, 'caption')} />;
};

/** The data group's adapters, by element type. */
export const DATA_ADAPTERS: Readonly<Record<string, ElementAdapter>> = {
  'stat-tile': statTile,
  table,
  'key-value': keyValue,
  badge,
  timeline,
  chart,
};
