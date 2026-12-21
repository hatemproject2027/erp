import {minor,type ReportAccount,type ReportLine} from './reports';
export type CashAccount=ReportAccount&{cash_flow?:string|null};export type CashLine=ReportLine&{entry_id?:string};
export function cashFlowModel(accounts:CashAccount[],lines:CashLine[],from:string){
 const account=new Map(accounts.map(a=>[a.id,a]));const isCash=(l:CashLine)=>['1710','1720'].includes(account.get(l.account_id)?.code??'');const net=(l:CashLine)=>minor(l.debit)-minor(l.credit);
 const opening=lines.filter(l=>isCash(l)&&(l.date<from||l.is_opening)).reduce((s,l)=>s+net(l),0n),closing=lines.filter(isCash).reduce((s,l)=>s+net(l),0n),period=lines.filter(l=>l.date>=from&&!l.is_opening),cashEntries=new Set(period.filter(isCash).map(l=>l.entry_id));
 const resultLine=(l:CashLine)=>['revenue','expense'].includes(account.get(l.account_id)?.category??'');
 const profit=-period.filter(resultLine).reduce((s,l)=>s+net(l),0n),adjustment=period.filter(l=>!cashEntries.has(l.entry_id)&&resultLine(l)).reduce((s,l)=>s+net(l),0n);
 const flows:Record<string,bigint>={operating:profit+adjustment,investing:0n,financing:0n},missing:Record<string,bigint>={};
 for(const l of period){if(!cashEntries.has(l.entry_id)||isCash(l)||resultLine(l))continue;const a=account.get(l.account_id),flow=a?.cash_flow;if(flow&&flow in flows)flows[flow]-=net(l);else{const code=a?.code??l.account_id;missing[code]=(missing[code]??0n)-net(l)}}
 return {profit,adjustment,opening,closing,flows,missing,difference:closing-opening-Object.values(flows).reduce((s,v)=>s+v,0n)};
}
