import {describe,it,expect} from 'vitest';import {cashFlowModel} from './cashFlow';
const accounts=[{id:'cash',code:'1710',name:'Cash',category:'asset'},{id:'capital',code:'3110',name:'Capital',category:'equity',cash_flow:'financing'},{id:'expense',code:'6210',name:'Expense',category:'expense'},{id:'depreciation',code:'1190',name:'Depreciation',category:'asset'}];
describe('indirect cash flow',()=>{
 it('reconciles cash capital financing',()=>{const m=cashFlowModel(accounts,[{entry_id:'a',date:'2026-01-01',description:'capital',account_id:'cash',debit:'100',credit:'0'},{entry_id:'a',date:'2026-01-01',description:'capital',account_id:'capital',debit:'0',credit:'100'}],'2026-01-01');expect(m.flows.financing).toBe(10000n);expect(m.difference).toBe(0n)});
 it('adds back wholly noncash expenses',()=>{const m=cashFlowModel(accounts,[{entry_id:'d',date:'2026-01-01',description:'depreciation',account_id:'expense',debit:'10',credit:'0'},{entry_id:'d',date:'2026-01-01',description:'depreciation',account_id:'depreciation',debit:'0',credit:'10'}],'2026-01-01');expect(m.profit).toBe(-1000n);expect(m.adjustment).toBe(1000n);expect(m.difference).toBe(0n)})
});
