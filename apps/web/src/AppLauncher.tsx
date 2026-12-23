import {useState} from 'react';
const apps:Record<string,{label:string;description:string;color:string;path:string}>={
 'إدارة الأتيليه':{label:'الأتيليه',description:'العملاء والقطع والحجوزات والتحصيل',color:'#aa6f93',path:'M9 3h6l-1 5 6 13H4L10 8 9 3 M9 12h6 M10 8h4'},
 'الرئيسية':{label:'لوحة القيادة',description:'الأرصدة وأداء المشروع',color:'#189e91',path:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z'},
 'المركز الرئيسي':{label:'المركز الرئيسي',description:'متابعة المجموعة والمشروعات',color:'#7c5a92',path:'M3 21V9l9-6 9 6v12 M9 21v-7h6v7 M7 10h1 M16 10h1'},
 'قيود اليومية':{label:'المحاسبة',description:'القيود والترحيل والمستندات',color:'#567fbc',path:'M5 3h14v18H5z M8 7h8 M8 11h8 M8 15h3 M8 18h3 M15 15v3'},
 'المخزون':{label:'المخزون',description:'الأصناف والمبيعات وحركات التكلفة',color:'#cb8652',path:'m3 7 9-4 9 4v10l-9 4-9-4V7 M3 7l9 4 9-4 M12 11v10 M7 5l10 4'},
 'الحجوزات':{label:'الحجوزات',description:'الأتيليه والملعب والمواعيد',color:'#b75c87',path:'M4 5h16v16H4z M8 2v6 M16 2v6 M4 10h16 M8 14h2 M14 14h2 M8 18h2'},
 'ميزان المراجعة':{label:'ميزان المراجعة',description:'مراجعة الأرصدة والحركات',color:'#76945a',path:'M12 3v18 M6 21h12 M4 7h16 M5 7l-3 7h6L5 7 M19 7l-3 7h6l-3-7'},
 'التقارير المالية':{label:'التقارير',description:'القوائم المالية والأستاذ والتصدير',color:'#9d6baf',path:'M4 20V4 M4 20h17 M8 16v-5 M13 16V7 M18 16V4'},
 'المستخدمون والصلاحيات':{label:'المستخدمون',description:'الحسابات والأدوار والصلاحيات',color:'#518f9f',path:'M16 21v-3a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v3 M9 10a4 4 0 1 0 0-8 4 4 0 0 0 0 8 M18 8h4 M20 6v4 M20 15v6'},
 'إعدادات المشروع':{label:'الإعدادات',description:'الموازنات وإقفال الفترات',color:'#797b8d',path:'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8 M12 2v3 M12 19v3 M2 12h3 M19 12h3 M5 5l2 2 M17 17l2 2 M5 19l2-2 M17 7l2-2'},
 'سجل التدقيق':{label:'سجل التدقيق',description:'تتبّع العمليات والتغييرات',color:'#ac8c43',path:'M12 3a9 9 0 1 1-8 5 M3 3v6h6 M12 7v5l3 2'},
 'دليل الحسابات':{label:'دليل الحسابات',description:'الحسابات وتصنيف التدفقات',color:'#66849b',path:'M4 3h16v18H4z M8 7h8 M8 11h8 M8 15h8 M8 18h5'}
};
export function AppLauncher({pages,onOpen,email}:{pages:string[];onOpen:(page:string)=>void;email:string}){
 const [search,setSearch]=useState('');const visible=pages.filter(p=>apps[p]&&`${p} ${apps[p].label} ${apps[p].description}`.includes(search.trim()));
 return <div className="app-launcher"><div className="launcher-welcome"><span className="launcher-eyebrow">HATEN ERP SYSTEM</span><h2>مساحة أعمالك، في مكان واحد</h2><p>اختر التطبيق الذي تريد العمل عليه</p><div className="launcher-search"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10" cy="10" r="6"/><path d="m15 15 5 5"/></svg><input aria-label="البحث عن تطبيق" placeholder="ابحث عن تطبيق…" value={search} onChange={e=>setSearch(e.target.value)}/>{search&&<button aria-label="مسح البحث" onClick={()=>setSearch('')}>×</button>}</div></div><nav className="launcher-grid" aria-label="تطبيقات النظام">{visible.map(p=>{const app=apps[p];return <button className="launcher-tile" key={p} onClick={()=>onOpen(p)}><span className="launcher-app-icon" style={{background:app.color}}><svg viewBox="0 0 24 24" aria-hidden="true"><path d={app.path}/></svg></span><strong>{app.label}</strong><span>{app.description}</span></button>})}</nav>{!visible.length&&<p className="empty">لا توجد تطبيقات تطابق البحث.</p>}<footer className="launcher-footer"><span>تظهر التطبيقات حسب صلاحيات حسابك</span><span dir="ltr">{email}</span></footer></div>
}
