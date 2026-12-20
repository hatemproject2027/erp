import { describe, expect, it } from 'vitest';
import { minorUnits, validateEntry } from './index';
describe('exact accounting arithmetic', () => {
  it('preserves decimal precision', () => expect(minorUnits('0.10') + minorUnits('0.20')).toBe(30n));
  it('rejects unbalanced entries', () => expect(() => validateEntry([{debit:'1',credit:'0'},{debit:'0',credit:'0.99'}])).toThrow());
  it('rejects dual sided lines', () => expect(() => validateEntry([{debit:'1',credit:'1'},{debit:'0',credit:'1'}])).toThrow());
  it('accepts balanced entries', () => expect(validateEntry([{debit:'100.25',credit:'0'},{debit:'0',credit:'100.25'}]).debit).toBe(10025n));
  it('rejects rounding and negative inputs', () => { for (const value of ['1.001','-1','1e3','NaN']) expect(() => minorUnits(value)).toThrow(); });
});
