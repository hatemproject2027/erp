begin;
alter table public.attachments add column original_name text;
alter table public.attachments add column content_type text;
alter table public.attachments add column deleted_at timestamptz;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('erp-documents','erp-documents',false,10485760,array['image/jpeg','image/png','application/pdf']) on conflict(id) do nothing;
create function public.can_upload_document(p_path text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare e public.journal_entries;r public.erp_role;parts text[];
begin
 parts:=string_to_array(p_path,'/');if array_length(parts,1)<>3 then return false;end if;
 begin select * into e from public.journal_entries where id=parts[2]::uuid and project_id=parts[1]::uuid;exception when invalid_text_representation then return false;end;
 if e.id is null or e.status='deleted' then return false;end if;
 r:=public.erp_role_for(e.project_id);
 if exists(select 1 from public.fiscal_locks where project_id=e.project_id and e.date<=locked_through) then return false;end if;
 return coalesce((public.erp_hq() and r in ('accountant','finance')) or (r='manager' and e.status='draft' and e.created_by=auth.uid()),false);
end $$;
create function public.can_read_document(p_path text) returns boolean language sql stable security definer set search_path='' as $$
select exists(select 1 from public.attachments a join public.journal_entries e on e.id=a.entry_id where a.storage_path=p_path and a.deleted_at is null and e.status<>'deleted' and public.erp_role_for(a.project_id) is not null)
$$;
create policy erp_document_upload on storage.objects for insert to authenticated with check(bucket_id='erp-documents' and public.can_upload_document(name));
create policy erp_document_read on storage.objects for select to authenticated using(bucket_id='erp-documents' and public.can_read_document(name));
create function public.register_document(p_project uuid,p_entry uuid,p_path text,p_name text,p_type text) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 perform 1 from public.projects where id=p_project for update;
 if split_part(p_path,'/',1)<>p_project::text or split_part(p_path,'/',2)<>p_entry::text or not public.can_upload_document(p_path) then raise exception 'Permission denied';end if;
 if p_type not in ('image/jpeg','image/png','application/pdf') or p_name is null or length(trim(p_name)) not between 1 and 255 then raise exception 'Invalid document';end if;
 if not exists(select 1 from storage.objects where bucket_id='erp-documents' and name=p_path) then raise exception 'Upload document first';end if;
 insert into public.attachments(project_id,entry_id,storage_path,created_by,original_name,content_type) values(p_project,p_entry,p_path,auth.uid(),p_name,p_type) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'register_document',result,jsonb_build_object('entry',p_entry,'name',p_name));return result;
end $$;
create function public.remove_document(p_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare a public.attachments;e public.journal_entries;
begin
 select * into a from public.attachments where id=p_id;
 if not found then raise exception 'Document not found';end if;
 if not public.erp_hq() or public.erp_role_for(a.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=a.project_id for update;
 select * into e from public.journal_entries where id=a.entry_id;
 if exists(select 1 from public.fiscal_locks where project_id=a.project_id and e.date<=locked_through) then raise exception 'Fiscal period locked';end if;
 update public.attachments set deleted_at=now() where id=p_id;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data) values(a.project_id,auth.uid(),'remove_document',p_id,to_jsonb(a));
end $$;
revoke all on function public.can_upload_document(text),public.can_read_document(text),public.register_document(uuid,uuid,text,text,text),public.remove_document(uuid) from public,anon;
grant execute on function public.can_upload_document(text),public.can_read_document(text),public.register_document(uuid,uuid,text,text,text),public.remove_document(uuid) to authenticated;
commit;
