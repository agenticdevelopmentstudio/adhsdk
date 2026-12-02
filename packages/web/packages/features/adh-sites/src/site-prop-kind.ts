// Which field the arranger's settings column draws for a catalog prop, read from the prop's JSON
// Schema. Kept apart from the editor so every catalog prop can be sorted in a test without React.
//
// The sort, checked against every prop in the catalog snapshot:
//  - a string with an `enum` is a select;
//  - a string that may run to 2000 characters or more (a paragraph, Markdown, code), or one named
//    `markdown`, `body`, `content` or `code`, is a text area. A 200-character cut would also catch
//    every 500-character title and label, which are one line;
//  - any other string, and a string-or-number choice (a stat tile's value, a steps element's
//    current step), is a text field;
//  - a boolean is a switch, an integer or a number a number field;
//  - an array, an object, or a choice that admits one, is JSON.

import type { SiteCatalogProp } from '@adh-sdk/site-renderer';

/** The field a prop is edited with. */
export type SitePropKind = 'text' | 'longText' | 'enum' | 'boolean' | 'number' | 'json';

type Schema = Record<string, unknown>;

const LONG_TEXT_LENGTH = 2000;
const LONG_TEXT_NAMES: ReadonlySet<string> = new Set(['markdown', 'body', 'content', 'code']);

function isSchema(value: unknown): value is Schema {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** The schema's alternatives: its `anyOf` or `oneOf` branches, or the schema itself. */
function branchesOf(schema: Schema): Schema[] {
  const choice = schema.anyOf ?? schema.oneOf;
  return Array.isArray(choice) ? choice.filter(isSchema) : [schema];
}

function typeOf(schema: Schema): string | undefined {
  return typeof schema.type === 'string' ? schema.type : undefined;
}

/** The field a catalog prop is edited with, from its schema and name. */
export function sitePropKind(prop: SiteCatalogProp): SitePropKind {
  const branches = branchesOf(prop.schema);
  const types = branches.map(typeOf);
  if (branches.length > 1) {
    const scalar = types.every((type) => type === 'string' || type === 'number' || type === 'integer');
    return scalar && types.includes('string') ? 'text' : 'json';
  }
  const schema = branches[0] ?? prop.schema;
  switch (typeOf(schema)) {
    case 'string': {
      if (Array.isArray(schema.enum)) return 'enum';
      const max = typeof schema.maxLength === 'number' ? schema.maxLength : 0;
      return max >= LONG_TEXT_LENGTH || LONG_TEXT_NAMES.has(prop.name) ? 'longText' : 'text';
    }
    case 'boolean':
      return 'boolean';
    case 'integer':
    case 'number':
      return 'number';
    default:
      return 'json';
  }
}

/** An enum prop's values in the catalog's order, or an empty list for a prop that is not one. */
export function sitePropEnum(prop: SiteCatalogProp): string[] {
  const values = prop.schema.enum;
  return Array.isArray(values) ? values.filter((value): value is string => typeof value === 'string') : [];
}
