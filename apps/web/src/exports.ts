export type ExportRow=Record<string,string|number|bigint|null|undefined>;
export async function workbookBuffer(title:string,rows:ExportRow[]){
 const {Workbook}=await import('exceljs');const book=new Workbook();book.creator='Haten ERP System';const sheet=book.addWorksheet('التقرير',{views:[{rightToLeft:true,state:'frozen',ySplit:2}]});
 const keys=[...new Set(rows.flatMap(r=>Object.keys(r)))];sheet.addRow([title]);sheet.addRow(keys);
 for(const row of rows)sheet.addRow(keys.map(k=>row[k]===null||row[k]===undefined?'':String(row[k])));
 sheet.columns=keys.map(()=>({width:24}));sheet.getRow(1).font={bold:true,size:16};sheet.getRow(2).font={bold:true,color:{argb:'FFFFFFFF'}};sheet.getRow(2).fill={type:'pattern',pattern:'solid',fgColor:{argb:'FF147A70'}};sheet.eachRow(row=>{row.alignment={horizontal:'right',vertical:'middle',wrapText:true}});if(keys.length)sheet.autoFilter={from:{row:2,column:1},to:{row:2,column:keys.length}};
 return book.xlsx.writeBuffer();
}
export async function downloadWorkbook(title:string,rows:ExportRow[]){const bytes=await workbookBuffer(title,rows);const url=URL.createObjectURL(new Blob([new Uint8Array(bytes)],{type:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'}));const a=document.createElement('a');a.href=url;a.download=title.replace(/[\\/:*?"<>|]/g,'-')+'.xlsx';a.click();setTimeout(()=>URL.revokeObjectURL(url),30000)}
