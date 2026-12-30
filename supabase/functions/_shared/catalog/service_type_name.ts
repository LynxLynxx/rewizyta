import { defaultServiceTypeNames } from './default_names.ts';

/** What a renderer writes for a type whose default name this server does not know. */
export const unknownServiceTypeName = 'przegląd';

/**
 * The name to show outside the app for a `service_types` row: the user's own
 * `name`, else the default's Polish name by `template_key` (a default keeps a
 * null `name` until the user renames it). A key this server does not know (an
 * app release that added a default before these functions were redeployed)
 * gets a neutral word rather than failing the message.
 */
export function serviceTypeName(row: { name: string | null; template_key: string | null }): string {
  if (row.name !== null) return row.name;
  const name = row.template_key === null ? undefined : defaultServiceTypeNames[row.template_key];
  if (name !== undefined) return name;
  // The key is user-writable text, so it stays out of the log.
  console.warn('service type without a name and an unknown template_key');
  return unknownServiceTypeName;
}
