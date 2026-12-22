export function escapeCsvCell(value: unknown, delimiter: ',' | ';' = ';'): string {
  const raw = value == null ? '' : String(value);
  const formulaSafe =
    raw.length > 0 && ['=', '+', '-', '@', '\t', '\r'].includes(raw[0]) ? `'${raw}` : raw;
  if (
    formulaSafe.includes(delimiter) ||
    formulaSafe.includes('"') ||
    formulaSafe.includes('\n') ||
    formulaSafe.includes('\r')
  ) {
    return `"${formulaSafe.replace(/"/g, '""')}"`;
  }
  return formulaSafe;
}
