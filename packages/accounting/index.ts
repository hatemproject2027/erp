export function minorUnits(value: string): bigint {
  if (!/^\d{1,16}(\.\d{1,2})?$/.test(value)) throw new Error('Invalid monetary amount');
  const [whole, fraction = ''] = value.split('.');
  return BigInt(whole) * 100n + BigInt(fraction.padEnd(2, '0'));
}
export type Line = { debit: string; credit: string };
export function validateEntry(lines: Line[]) {
  if (lines.length < 2) throw new Error('At least two lines required');
  let debit = 0n, credit = 0n;
  for (const line of lines) {
    const d = minorUnits(line.debit), c = minorUnits(line.credit);
    if ((d > 0n) === (c > 0n)) throw new Error('Exactly one positive side required');
    debit += d; credit += c;
  }
  if (debit !== credit) throw new Error('Unbalanced entry');
  return { debit, credit };
}
