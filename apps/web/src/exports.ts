export type ExportRow=Record<string,string|number|bigint|null|undefined>;
export async function workbookBuffer(title:string,rows:ExportRow[]){
 const {default:writeExcel}=await import('write-excel-file/universal-single-thread');
 const keys=[...new Set(rows.flatMap(r=>Object.keys(r)))];
 const cell=(value:string)=>({type:String,value,align:'right' as const});
 const data=[[{...cell(title),fontWeight:'bold' as const,fontSize:16}],keys.map(k=>({...cell(k),fontWeight:'bold' as const,backgroundColor:'#147A70',textColor:'#FFFFFF'})),...rows.map(r=>keys.map(k=>cell(r[k]===null||r[k]===undefined?'':String(r[k]))))];
 return writeExcel(data,{sheet:'التقرير',rightToLeft:true,columns:keys.map(()=>({width:24}))}).toArrayBuffer();
}
export async function downloadWorkbook(title:string,rows:ExportRow[]){const bytes=await workbookBuffer(title,rows);const url=URL.createObjectURL(new Blob([bytes],{type:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'}));const a=document.createElement('a');a.href=url;a.download=title.replace(/[\\/:*?"<>|]/g,'-')+'.xlsx';a.click();setTimeout(()=>URL.revokeObjectURL(url),30000)}
