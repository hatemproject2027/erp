import {describe,it,expect} from 'vitest';import {reportModel,money} from './reports';
describe('financial statement arithmetic',()=>{
 it('formats negative fractional balances',()=>expect(money(-10n)).toBe('-0.10'));
 it('separates opening and period movements and balances the equation',()=>{const accounts=[{id:'cash',code:'1710',name:'Cash',category:'asset'},{id:'capital',code:'3110',name:'Capital',category:'equity'},{id:'sales',code:'4110',name:'Sales',category:'revenue'}];const lines=[{date:'2025-12-31',account_id:'cash',description:'Opening',debit:'100',credit:'0'},{date:'2025-12-31',account_id:'capital',description:'Opening',debit:'0',credit:'100'},{date:'2026-01-01',account_id:'cash',description:'Sale',debit:'20.10',credit:'0'},{date:'2026-01-01',account_id:'sales',description:'Sale',debit:'0',credit:'20.10'}];const m=reportModel(accounts,lines,'2026-01-01');expect(m.balances[0].opening).toBe(10000n);expect(m.profit).toBe(2010n);expect(m.difference).toBe(0n)});
});
