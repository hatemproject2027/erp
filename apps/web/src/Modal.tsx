import {useEffect,useRef,useId,type ReactNode} from 'react';
export function Modal({title,onClose,busy,children}:{title:string;onClose:()=>void;busy:boolean;children:ReactNode}){
 const titleId=useId();
 const ref=useRef<HTMLDialogElement>(null),close=useRef(onClose),working=useRef(busy);close.current=onClose;working.current=busy;
 useEffect(()=>{const dialog=ref.current!;const previous=document.activeElement as HTMLElement|null;dialog.showModal();const overflow=document.body.style.overflow;document.body.style.overflow='hidden';return()=>{dialog.close();document.body.style.overflow=overflow;previous?.focus()}},[]);
 return <dialog ref={ref} className="journal-dialog" onCancel={e=>{e.preventDefault();if(!working.current)close.current()}} aria-labelledby={titleId}><div className="dialog-heading"><div><small>إدارة القيود المحاسبية</small><h2 id={titleId}>{title}</h2></div><button type="button" className="icon-button" aria-label="إغلاق النافذة" disabled={busy} onClick={onClose}>×</button></div>{children}</dialog>
}
