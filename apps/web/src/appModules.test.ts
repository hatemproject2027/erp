import {describe,it,expect} from 'vitest';import {availableModules} from './appModules';
describe('application navigation',()=>{
 it('keeps only permitted pages',()=>{const modules=availableModules(['الرئيسية','قيود اليومية','المخزون']);expect(modules.map(m=>m.name)).toEqual(['لوحة القيادة','المحاسبة','المخزون']);expect(modules.find(m=>m.name==='المحاسبة')?.pages).toEqual(['قيود اليومية'])});
 it('uses permitted fallback when a module home is unavailable',()=>{const modules=availableModules(['التقارير المالية','سجل التدقيق']);expect(modules[0].home).toBe('التقارير المالية');expect(modules[1].home).toBe('سجل التدقيق')});
 it('returns no applications for empty permissions',()=>expect(availableModules([])).toEqual([]));
 it('keeps the new atelier workspace separate from general bookings',()=>{const modules=availableModules(['إدارة الأتيليه','الحجوزات']);expect(modules.find(m=>m.name==='الأتيليه')?.pages).toEqual(['إدارة الأتيليه']);expect(modules.find(m=>m.name==='الحجوزات')?.pages).toEqual(['الحجوزات'])});
});
