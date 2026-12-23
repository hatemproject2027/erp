export const appModules=[
 {name:'لوحة القيادة',home:'الرئيسية',pages:['الرئيسية']},
 {name:'المحاسبة',home:'قيود اليومية',pages:['قيود اليومية','الفواتير','ميزان المراجعة','التقارير المالية','دليل الحسابات']},
 {name:'المخزون',home:'المخزون',pages:['المخزون']},
 {name:'الحجوزات',home:'الحجوزات',pages:['الحجوزات']},
 {name:'الأتيليه',home:'إدارة الأتيليه',pages:['إدارة الأتيليه']},
 {name:'المركز الرئيسي',home:'المركز الرئيسي',pages:['المركز الرئيسي']},
 {name:'الإعدادات',home:'إعدادات المشروع',pages:['إعدادات المشروع','المستخدمون والصلاحيات','سجل التدقيق']},
];
export function availableModules(pages:string[]){return appModules.map(m=>({...m,pages:m.pages.filter(p=>pages.includes(p))})).filter(m=>m.pages.length).map(m=>({...m,home:m.pages.includes(m.home)?m.home:m.pages[0]}))}
