export type ReportLine={date:string;description:string;account_id:string;debit:string;credit:string;is_opening?:boolean};
export type ReportAccount={id:string;code:string;name:string;category:string};
export function minor(value:string){if(!/^\d+(\.\d{1,2})?$/.test(value))throw Error('Invalid money');const [a,b='']=value.split('.');return BigInt(a)*100n+BigInt(b.padEnd(2,'0'))}
export function money(n:bigint){const a=n<0n?-n:n;return `${n<0n?'-':''}${a/100n}.${String(a%100n).padStart(2,'0')}`}
export function reportModel(accounts:ReportAccount[],lines:ReportLine[],from:string){
 const balances=accounts.map(a=>{const data=lines.filter(l=>l.account_id===a.id);const opening=data.filter(l=>(l.date<from||l.is_opening)).reduce((s,l)=>s+minor(l.debit)-minor(l.credit),0n),period=data.filter(l=>l.date>=from&&!l.is_opening),debit=period.reduce((s,l)=>s+minor(l.debit),0n),credit=period.reduce((s,l)=>s+minor(l.credit),0n);return {...a,opening,debit,credit,closing:opening+debit-credit}});
 const movement=(prefix:string)=>balances.filter(a=>a.code.startsWith(prefix)).reduce((s,a)=>s+a.debit-a.credit,0n);
 const revenue=-movement('4')+movement('49'),cost=movement('5'),selling=movement('61'),admin=balances.filter(a=>a.code.startsWith('6')&&!['61','68','69'].some(p=>a.code.startsWith(p))).reduce((s,a)=>s+a.debit-a.credit,0n),other=-movement('49'),finance=movement('68'),tax=movement('69'),gross=revenue-cost,operating=gross-selling-admin+other,profit=operating-finance-tax,oci=-movement('8');
 const income:[string,bigint][]=[['إيرادات النشاط',revenue],['تكلفة النشاط',cost],['مجمل الربح',gross],['بيع وتسويق',selling],['مصروفات إدارية وتشغيلية',admin],['إيرادات أخرى',other],['الربح التشغيلي EBIT',operating],['تمويل',finance],['الربح قبل الضريبة',operating-finance],['ضريبة الدخل',tax],['صافي الربح',profit]];
 const category=(c:string)=>balances.filter(a=>a.category===c).reduce((s,a)=>s+a.closing,0n);
 const assets=category('asset'),liabilities=-category('liability'),equity=-category('equity')-category('revenue')-category('expense')-category('oci');
 return {balances,income,profit,oci,assets,liabilities,equity,difference:assets-liabilities-equity};
}
