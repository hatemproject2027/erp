import {useState} from 'react';import {downloadWorkbook,type ExportRow} from './exports';
export function ExportButton({title,rows}:{title:string;rows:ExportRow[]}){const [busy,setBusy]=useState(false),[error,setError]=useState('');return <span><button disabled={busy} onClick={async()=>{setBusy(true);setError('');try{await downloadWorkbook(title,rows)}catch{setError('تعذر إنشاء ملف Excel')}finally{setBusy(false)}}}>{busy?'جارٍ إعداد Excel…':'تصدير Excel'}</button>{error&&<small role="alert">{error}</small>}</span>}

