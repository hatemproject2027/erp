import {useRef,useState} from 'react';
import {Modal} from './Modal';
export function useConfirmation(){
 const [text,setText]=useState('');const pending=useRef<((value:boolean)=>void)|null>(null);
 function answer(value:boolean){pending.current?.(value);pending.current=null;setText('')}
 function ask(message:string){if(pending.current)return Promise.resolve(false);setText(message);return new Promise<boolean>(resolve=>{pending.current=resolve})}
 const popup=text?<Modal title="تأكيد الإجراء" busy={false} onClose={()=>answer(false)}><div className="dialog-body"><p>{text}</p><small>راجع العملية قبل المتابعة.</small></div><div className="dialog-footer"><button type="button" autoFocus onClick={()=>answer(false)}>رجوع</button><button type="button" className="primary" onClick={()=>answer(true)}>تأكيد ومتابعة</button></div></Modal>:null;
 return {ask,popup};
}
